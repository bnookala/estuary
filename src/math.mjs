export const dot=(a,b)=>a[0]*b[0]+a[1]*b[1]+a[2]*b[2]
export const cross=(a,b)=>[a[1]*b[2]-b[1]*a[2],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-b[0]*a[1]]
export const unit=a=>{const n=Math.hypot(...a);return a.map(x=>x/n)}
export function camera(eye,az,tilt,aspect,fov=48,mirror=false){
  const t=mirror?-tilt:tilt
  const forward=[Math.sin(az)*Math.cos(t),-Math.sin(t),-Math.cos(az)*Math.cos(t)]
  const right=[Math.cos(az),0,Math.sin(az)],up=cross(right,forward)
  const e=mirror?[eye[0],-6.36-eye[1],eye[2]]:eye
  const far=33000,near=Math.max(.24,eye[1]*.027),f=1/Math.tan(fov*Math.PI/360)
  const a=(far+near)/(far-near),b=-2*far*near/(far-near)
  const rows=[right,up,forward,forward],scales=[f/aspect,mirror?-f:f,a,1]
  const matrix=new Float32Array(16)
  for(let i=0;i<4;i++){
    for(let j=0;j<3;j++)matrix[j*4+i]=rows[i][j]*scales[i]
    matrix[12+i]=-dot(rows[i],e)*scales[i]+(i===2?b:0)
  }
  return {matrix,forward,right,up,f,aspect,e}
}
export function sunMatrix(sun,x,z,extent) {
  const side=unit(cross([0,1,0],sun)),vertical=cross(sun,side)
  const mat=new Float32Array(16)
  for(let i=0;i<3;i++){
    mat[4*i]=side[i]/extent;mat[4*i+1]=vertical[i]/extent;mat[4*i+2]=-sun[i]/6000
  }
  mat[12]=-mat[0]*x-mat[8]*z
  mat[13]=-mat[1]*x-mat[9]*z
  mat[14]=-mat[2]*x-mat[10]*z
  mat[15]=1
  return mat
}
