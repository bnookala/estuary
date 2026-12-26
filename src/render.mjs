import {vessels} from './marine.mjs'
import {camera,sunMatrix,unit} from './math.mjs'
import {vertex,fragment,skyVertex,skyFragment} from './shaders.mjs'
import {ranges} from './world.mjs'
import {clamp} from './plan.mjs'
import {makeTraffic} from './motion.mjs'

export function renderer(canvas,kit,grain){
  const gl=canvas.getContext('webgl2',{antialias:true,alpha:false,preserveDrawingBuffer:false})
  if(!gl)throw new Error('This viewer requires WebGL 2. Enable graphics acceleration and reopen the file.')
  function program(vs,fs){
    const prog=gl.createProgram()
    for(const [type,src] of [[gl.VERTEX_SHADER,vs],[gl.FRAGMENT_SHADER,fs]]){
      const shader=gl.createShader(type)
      gl.shaderSource(shader,'#version 300 es\nprecision highp float;\nprecision highp int;\n'+src)
      gl.compileShader(shader)
      if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS))throw new Error(gl.getShaderInfoLog(shader))
      gl.attachShader(prog,shader)
      gl.deleteShader(shader)
    }
    gl.linkProgram(prog)
    if(!gl.getProgramParameter(prog,gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(prog))
    const cache=new Map()
    return {use:()=>gl.useProgram(prog),set(key,val,int=false){
      if(!cache.has(key))cache.set(key,gl.getUniformLocation(prog,key))
      const loc=cache.get(key)
      if(loc===null)return
      if(int)gl.uniform1i(loc,val)
      else if(val.length===16)gl.uniformMatrix4fv(loc,false,val)
      else if(val.length===3)gl.uniform3fv(loc,val)
      else if(val.length===2)gl.uniform2fv(loc,val)
      else gl.uniform1f(loc,val)
    }}
  }
  const solid=program(vertex,fragment),shadow=program(vertex,'void main(){}'),sky=program(skyVertex,skyFragment)
  function texture(slot,depth=false) {
    const tex=gl.createTexture()
    gl.activeTexture(gl.TEXTURE0+slot);gl.bindTexture(gl.TEXTURE_2D,tex)
    const param=(name,value)=>gl.texParameteri(gl.TEXTURE_2D,name,value)
    param(gl.TEXTURE_MIN_FILTER,gl.LINEAR);param(gl.TEXTURE_MAG_FILTER,gl.LINEAR)
    param(gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE);param(gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
    if(depth)param(gl.TEXTURE_COMPARE_MODE,gl.COMPARE_REF_TO_TEXTURE)
    return tex
  }
  function target(slot,w,h,depth=false){
    const fb=gl.createFramebuffer(),tex=texture(slot,depth)
    gl.bindFramebuffer(gl.FRAMEBUFFER,fb)
    if(depth){
      gl.texImage2D(gl.TEXTURE_2D,0,gl.DEPTH_COMPONENT24,w,h,0,gl.DEPTH_COMPONENT,gl.UNSIGNED_INT,null)
      gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.TEXTURE_2D,tex,0)
      gl.drawBuffers([gl.NONE]);gl.readBuffer(gl.NONE)
    }else{
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,null)
      gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,tex,0)
      const rb=gl.createRenderbuffer()
      gl.bindRenderbuffer(gl.RENDERBUFFER,rb)
      gl.renderbufferStorage(gl.RENDERBUFFER,gl.DEPTH_COMPONENT24,w,h)
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.RENDERBUFFER,rb)
    }
    if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw Error('GPU framebuffer incomplete')
    return fb
  }
  texture(0)
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,grain)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.REPEAT)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.REPEAT)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
  gl.generateMipmap(gl.TEXTURE_2D)
  const farMap=target(1,4096,4096,true),closeMap=target(2,2048,2048,true)
  const mirror=target(3,704,400)
  gl.enable(gl.DEPTH_TEST);gl.depthFunc(gl.LEQUAL)
  const models=new Map()
  function upload(name,data,land=null){
    const vao=gl.createVertexArray(),geo=gl.createBuffer(),objects=gl.createBuffer()
    gl.bindVertexArray(vao)
    function attribute(i,n,stride,off,instanced){
      gl.enableVertexAttribArray(i)
      gl.vertexAttribPointer(i,n,gl.FLOAT,false,stride*4,off*4)
      if(instanced)gl.vertexAttribDivisor(i,1)
    }
    gl.bindBuffer(gl.ARRAY_BUFFER,geo)
    gl.bufferData(gl.ARRAY_BUFFER,data instanceof Float32Array?data:new Float32Array(data),gl.STATIC_DRAW)
    attribute(0,3,7,0);attribute(1,4,7,3)
    gl.bindBuffer(gl.ARRAY_BUFFER,objects)
    for(let i=0;i<4;i++)attribute(i+2,4,16,4*i,true)
    let elements
    if(land){
      elements=gl.createBuffer()
      gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,elements)
      gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,land.indices,gl.STATIC_DRAW)
    }
    models.set(name,{name,vao,geo,elements,patches:land?.patches,objects,len:data.length/7,count:0})
    gl.bindVertexArray(null)
  }
  for(const [name,arr] of Object.entries(kit)) upload(name,arr)
  upload('water',kit.surface)
  for(const name of ['saloon','coach','van','railcar','walker',...Object.keys(vessels).filter(k=>!['liner','coaster','yawl'].includes(k))])upload('moving-'+name,kit[name])
  upload('moving-foam',kit.surface)
  function setData(batch,data){
    batch.count=data.length/16
    if(!batch.count)return
    gl.bindBuffer(gl.ARRAY_BUFFER,batch.objects)
    gl.bufferData(gl.ARRAY_BUFFER,data instanceof Float32Array?data:new Float32Array(data),gl.DYNAMIC_DRAW)
  }
  function instance(data,x,y,z,w,h,d,c,a=0,m=0,q=0,l=0,r=0,slope=0){
    data.push(x,y,z,a,w,h,d,m,(c>>16)/255,((c>>8)&255)/255,(c&255)/255,q,l,r,slope,0)
  }
  let tiles,visibleTerrain,regional,farX,farZ,traffic,last=[],prevLight,broad,close,counts,nearX,nearZ,nearLight,reflectionKey=''
  function batches(eye,far=false) {
    const data={},levels=[0,0,0,0]
    for(const tile of tiles.values()){
      if(tile.fixed!==true&&((eye[0]-tile.x)**2+(eye[2]-tile.z)**2>(far?5300:9700)**2))continue
      for(const p of tile.items){
      const distSq=(p.x-eye[0])**2+Math.max(0,eye[1]-p.y-p.h)**2+(p.z-eye[2])**2
      if(far?p.level>1:distSq>ranges[p.level]**2)continue
      if(!far&&distSq>4100**2&&['spruce','crown'].includes(p.mesh))continue
      if(!far&&distSq>7500**2&&p.m!==10&&Math.max(p.w,p.d,p.h)<24)continue
      let name=p.m===10?'water':p.mesh
      if(!far&&distSq<205**2)name=name==='crown'?'elm':name==='spruce'?'fir':name
      levels[p.level]++
      instance(data[name]??=[],p.x,p.y,p.z,p.w,p.h,p.d,p.c,p.a,p.m,p.q,p.l,p.r,p.slope)
    }}
    for(const b of models.values())if(!b.name.startsWith('moving')&&b.name!=='terrain')setData(b,data[b.name]||[])
    counts=levels
  }
  function setWorld(world){
    tiles=new Map()
    for(const p of world.parts){
      const col=Math.floor(p.x/512),row=Math.floor(p.z/512),key=col*256+row
      if(!tiles.has(key))tiles.set(key,{items:[],x:(col+.5)*512,z:(row+.5)*512})
      const tile=tiles.get(key)
      if(p.m===10)tile.fixed=true
      tile.items.push(p)
    }
    regional=world.regional
    traffic=makeTraffic(world.p)
    const old=models.get('terrain')
    if(old){if(old.elements)gl.deleteBuffer(old.elements);gl.deleteBuffer(old.objects);gl.deleteBuffer(old.geo);gl.deleteVertexArray(old.vao)}
    upload('terrain',world.land.data,world.land)
    const data=[]
    instance(data,0,0,0,1,1,1,0x77835a,0,27)
    setData(models.get('terrain'),data)
    last=[];prevLight=null;nearLight=null;reflectionKey=''
  }
  function drawScene(pass){
    for(const b of models.values()){
      if(!b.count)continue
      const water=b.name==='water',motion=b.name.startsWith('moving')
      if(water&&pass!==0||pass===2&&(motion||['terrain','surface'].includes(b.name)))continue
      if(pass===1&&['lamp','bench','lobby','chiller','awning','porch','container'].includes(b.name))continue
      const wake=b.name==='moving-foam'
      if(wake&&pass!==0)continue
      if(wake){
        gl.depthMask(false)
        gl.enable(gl.BLEND);gl.blendFunc(gl.SRC_ALPHA,gl.ONE_MINUS_SRC_ALPHA)
        gl.enable(gl.POLYGON_OFFSET_FILL);gl.polygonOffset(-1,-2)
      }
      if(pass===1||water)gl.disable(gl.CULL_FACE)
      else {gl.enable(gl.CULL_FACE);gl.cullFace(gl.BACK)}
      gl.bindVertexArray(b.vao)
      if(b.elements){
        for(const patch of visibleTerrain)gl.drawElements(gl.TRIANGLES,patch.len,gl.UNSIGNED_INT,patch.start*4)
      }else gl.drawArraysInstanced(gl.TRIANGLES,0,b.len,b.count)
      if(wake){gl.depthMask(true);gl.disable(gl.BLEND);gl.disable(gl.POLYGON_OFFSET_FILL)}
    }
    gl.bindVertexArray(null)
    gl.disable(gl.CULL_FACE)
  }
  function renderMap(fb,matrix,res){
    gl.bindFramebuffer(gl.FRAMEBUFFER,fb)
    gl.viewport(0,0,res,res)
    gl.clear(gl.DEPTH_BUFFER_BIT)
    shadow.use();shadow.set('view',matrix)
    drawScene(2)
  }
  function draw(pose,light,time){
    const {eye,az,tilt}=pose
    const {width:w,height:h}=canvas
    const sun=unit(light.dir),useLocal=eye[1]<600
    if(prevLight!==light||Math.hypot(farX-eye[0],farZ-eye[2])>1170){
      farX=eye[0];farZ=eye[2]
      broad=sunMatrix(sun,farX,farZ,3490)
      batches(eye,true)
      renderMap(farMap,broad,4096)
      prevLight=light;last=[]
    }
    if(!last.length||Math.hypot(...eye.map((x,i)=>x-last[i]))>Math.max(16,eye[1]*.082)){
      batches(eye)
      visibleTerrain=models.get('terrain').patches.filter(p=>(p.x-eye[0])**2+(p.z-eye[2])**2<15400**2)
      last=eye.slice()
    }
    if(useLocal&&(nearLight!==light||Math.hypot(eye[0]-nearX,eye[2]-nearZ)>60)){
      nearLight=light;nearX=eye[0];nearZ=eye[2]
      close=sunMatrix(sun,nearX,nearZ,368)
      renderMap(closeMap,close,2048)
    }
    const moving={}
    const emit=(name,...args)=>instance(moving['moving-'+name]??=[],...args)
    if(Math.hypot(eye[0],eye[2])<7300)traffic(time,eye,emit)
    regional.move(time,eye,emit)
    for(const b of models.values())if(b.name.startsWith('moving'))setData(b,moving[b.name]||[])
    const render=(ref)=>{
      const cam=camera(eye,az,tilt,w/h,pose.fov,ref)
      gl.bindFramebuffer(gl.FRAMEBUFFER,ref?mirror:null)
      gl.viewport(0,0,ref?704:w,ref?400:h)
      gl.clear(gl.COLOR_BUFFER_BIT|gl.DEPTH_BUFFER_BIT)
      for(const pr of [sky,solid]){
        pr.use()
        pr.set('sun',sun);pr.set('day',light.day);pr.set('amber',light.amber)
        pr.set('eye',cam.e);pr.set('time',time);pr.set('grain',0,true)
        if(pr===sky){
          pr.set('forward',cam.forward)
          pr.set('right',cam.right.map(x=>x*w/h/cam.f))
          pr.set('up',cam.up.map(x=>x*(ref?-1:1)/cam.f))
          gl.drawArrays(gl.TRIANGLES,0,3)
        }
      }
      solid.set('view',cam.matrix);solid.set('shadowVP',broad);solid.set('localVP',close||broad)
      solid.set('hasLocal',Number(useLocal),true)
      solid.set('shadeMap',1,true);solid.set('localMap',2,true)
      solid.set('mirrored',Number(ref),true);solid.set('screen',[w,h])
      solid.set('reflection',ref?0:3,true)
      drawScene(ref?1:0)
    }
    const key=[...eye,az,tilt,light.day,light.amber,w,h,pose.fov,Math.floor(time*7)].join(',')
    if(key!==reflectionKey){render(true);reflectionKey=key}
    render(false)
    return counts
  }
  return {setWorld,draw}
}
