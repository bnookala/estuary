// Coordinates in the store always refer to the original, uncropped image.
// Keep a single viewport for both sides, with the wipe in screen space.
const tones={positive:'Positive',negative:'Negative',neutral:'Neutral'};
function parseBoxes(items=[]){
 if(!Array.isArray(items)||items.length>64)throw Error('Invalid box list.');
 return items.map(b=>{
   if(!b||!['A','B'].includes(b.view)||!Object.hasOwn(tones,b.sentiment)||
      !Array.isArray(b.rect)||b.rect.length!==4||b.rect.some(n=>!Number.isFinite(n)||n<0||n>1)||
      typeof b.note!=='string'||b.note.length>1500)throw Error('Invalid feature annotation.');
   const [x,y,w,h]=b.rect;
   if(!w||!h||x+w>1+1e-9||y+h>1+1e-9)throw Error('Box outside the image.');
   return {view:b.view,sentiment:b.sentiment,rect:b.rect,note:b.note};
 });
}
const inspection=(()=>{
 const stage=$('stage'),editor=$('editor'),note=$('boxNote'),list=$('boxList');
 const clamp=(v,min=0,max=1)=>Math.max(min,Math.min(max,v));
 const boxes=()=>vote()?.boxes||[], touches=new Map();
 const caption=b=>b.view+' · '+tones[b.sentiment];
 let scale=1,dx=0,dy=0,drawing=false,hidden=false,selected=-1,drag,pinch,gesture;
 const xy=e=>{
   const r=stage.getBoundingClientRect();
   return [(e.clientX-r.left)/r.width,(e.clientY-r.top)/r.height];
 };
 const source=([x,y])=>[clamp((x-dx)/scale),clamp((y-dy)/scale)];
 const cut=()=>Number($('wipe').value)/100;
 const pane=x=>mode==='split'?(x<cut()?'A':'B'):mode;

 function instructions(){
   stage.classList.toggle('compare',mode==='split');
   stage.classList.toggle('zoomed',scale>1);
   stage.classList.toggle('drawing',drawing);
   $('draw').setAttribute('aria-pressed',drawing);
   $('draw').disabled=boxes().length>=64;
   $('instructions').textContent=drawing?
    (mode==='split'?'Drag inside A or B to mark a feature. Choose a full view to draw across the divider.':'Drag a rectangle on '+mode+'. Press Esc to cancel.'):
    (scale>1?'Drag to pan. Click the percentage to fit.':'Scroll, pinch or double-click to zoom.')+(mode==='split'?' Drag the divider to compare.':'');
 }

 function position(node,[x,y,w,h]){
   Object.assign(node.style,{left:(100*(x*scale+dx))+'%',top:(100*(y*scale+dy))+'%',
     width:(100*w*scale)+'%',height:(100*h*scale)+'%'});
 }
 function transform(z,x,y){
   scale=clamp(z,1,12);dx=clamp(x,1-scale,0);dy=clamp(y,1-scale,0);
   for(const s of ['A','B'])$(s).style.transform='translate('+dx*100+'%,'+dy*100+'%) scale('+scale+')';
   $('fit').textContent=Math.round(100*scale)+'%';
   $('minus').disabled=scale===1;$('plus').disabled=scale===12;
   for(const element of stage.querySelectorAll('.box[data-i]')){
     const box=boxes()[+element.dataset.i];if(box)position(element,box.rect);
   }
   instructions();
 }
 function zoom(z,at=[.5,.5],origin=source(at)){
   z=clamp(z,1,12);transform(z,at[0]-origin[0]*z,at[1]-origin[1]*z);
 }
 function boxElement(b,i){
   const node=document.createElement('div');
   node.className='box';node.dataset.tone=b.sentiment;node.dataset.i=i;
   position(node,b.rect);
   const title=document.createElement('span');
   title.textContent=(i+1)+' '+({positive:'+',negative:'−',neutral:'•'})[b.sentiment];
   node.title=caption(b)+(b.note?' · '+b.note:'');
   node.append(title);
   if(i===selected){
     node.classList.add('active');
     for(const [x,y] of [[0,0],[0,1],[1,0],[1,1]]){
       const handle=document.createElement('i');
       handle.dataset.corner=''+x+y;
       Object.assign(handle.style,{left:100*x+'%',top:100*y+'%',cursor:x===y?'nwse-resize':'nesw-resize'});
       node.append(handle);
     }
   }
   $('regions'+b.view).append(node);
   return node;
 }
 function paint(){
   $('regionsA').replaceChildren();$('regionsB').replaceChildren();
   if(!hidden)boxes().forEach(boxElement);
   $('conceal').hidden=!boxes().length;
   $('conceal').textContent=hidden?'Show boxes':'Hide boxes';
   $('conceal').setAttribute('aria-pressed',hidden);
 }
 function entries(){
   list.replaceChildren();
   boxes().forEach((b,i)=>{
     const button=document.createElement('button'), title=document.createElement('b');
     title.textContent=(i+1)+' · '+caption(b);
     button.append(title);
     if(b.note)button.append('  '+b.note);
     button.title='Inspect box '+(i+1)+' on '+b.view;
     button.dataset.tone=b.sentiment;
     button.setAttribute('aria-pressed',selected===i);
     button.onclick=()=>focus(i);
     list.append(button);
   });
 }
 function pick(i){
   const b=boxes()[i];selected=b?i:-1;
   editor.hidden=!b;
   if(b){
     $('whichBox').textContent='Box '+(i+1)+' on '+b.view;
     for(const button of editor.querySelectorAll('[data-tone]'))
       button.setAttribute('aria-pressed',b.sentiment===button.dataset.tone);
     if(note.value!==b.note)note.value=b.note;
   }
   paint();entries();instructions();
 }
 function stop(){
   touches.clear();drag=pinch=gesture=null;stage.classList.remove('moving');
 }
 function cancel(){
   stop();drawing=false;pick(-1);
 }
 function focus(i){
   const b=boxes()[i];
   if(!b)return;
   cancel();hidden=false;view(b.view);
   const [x,y,w,h]=b.rect,z=clamp(.68/Math.max(w,h),1,12);
   zoom(z,[.5,.5],[x+w/2,y+h/2]);pick(i);
   editor.scrollIntoView({block:'nearest'});
 }
 function edit(fields,typing=false){
   const copy=boxes().slice();
   if(!copy[selected])return;
   copy[selected]={...copy[selected],...fields};
   update({boxes:copy},typing);
   if(typing){entries();return}
   pick(selected);
 }
 function reset(){
   hidden=false;cancel();transform(1,0,0);
 }
 function viewChanged(){
   if(selected>=0&&mode!=='split'&&boxes()[selected]?.view!==mode)pick(-1);
   instructions();
 }
 for(const b of editor.querySelectorAll('[data-tone]'))b.onclick=()=>edit({sentiment:b.dataset.tone});
 note.oninput=()=>edit({note:note.value},true);
 $('removeBox').onclick=()=>{
   const remaining=boxes().filter((_,i)=>i!==selected);
   if(!remaining.length&&!vote()?.preferred&&!vote()?.tags.length&&!vote()?.note){
     answers.delete(card().id);persist();refresh();
   }else update({boxes:remaining});
   cancel();
 };
 $('doneBox').onclick=cancel;
 $('conceal').onclick=()=>{hidden=!hidden;cancel()};
 $('draw').onclick=()=>{
   const enter=!drawing;
   cancel();drawing=enter;hidden=false;paint();instructions();
 };
 $('plus').onclick=()=>zoom(scale*1.5);
 $('minus').onclick=()=>zoom(scale/1.5);
 $('fit').onclick=()=>transform(1,0,0);
 stage.addEventListener('wheel',e=>{
   if(drag||pinch||gesture)return;
   if(e.deltaY>0&&scale===1&&!e.ctrlKey)return;
   e.preventDefault();
   const delta=e.deltaY*(e.deltaMode===1?16:1);
   zoom(scale*Math.exp(-clamp(delta*(e.ctrlKey ? .012:.003),-.7,.7)),xy(e));
 },{passive:false});
 stage.ondblclick=e=>{
   if(!drawing&&!e.target.closest('.box,#divider'))zoom(scale>1?1:3,xy(e));
 };
 // Safari desktop pinch events do not always synthesize control-wheel.
 stage.addEventListener('gesturestart',e=>{
   e.preventDefault();
   if(!touches.size)gesture={scale,at:Number.isFinite(e.clientX)?xy(e):[.5,.5]};
 });
 stage.addEventListener('gesturechange',e=>{
   e.preventDefault();if(gesture)zoom(gesture.scale*e.scale,gesture.at);
 });
 stage.addEventListener('gestureend',()=>{gesture=null});

 function fingers(){
   const [a,b]=[...touches.values()];
   return {mid:[(a[0]+b[0])/2,(a[1]+b[1])/2],
     d:Math.hypot((a[0]-b[0])*stage.clientWidth,(a[1]-b[1])*stage.clientHeight)};
 }
 function divider(x){
   $('wipe').value=String(Math.round(clamp(x)*100));view('split');
 }
 function drawRect(a,b){
   return [Math.min(a[0],b[0]),Math.min(a[1],b[1]),Math.abs(b[0]-a[0]),Math.abs(b[1]-a[1])];
 }
 stage.onpointerdown=e=>{
   if(e.button!==0||gesture)return;
   e.preventDefault();stage.setPointerCapture(e.pointerId);
   const at=xy(e);touches.set(e.pointerId,at);
   if(touches.size>1){
     if(touches.size===2){
       if(drag?.type==='wipe')divider(drag.initialSplit);
       drag=null;stage.classList.remove('moving');paint();
       const f=fingers();pinch={origin:source(f.mid),scale,d:Math.max(1,f.d)};
     }
     return;
   }
   const loc=source(at),hit=e.target.closest('.box');
   const start={id:e.pointerId,at,loc,dx,dy};
   if(drawing&&boxes().length<64){
     const s=pane(at[0]);
     const preview=document.createElement('div');
     preview.className='box active';preview.dataset.tone='neutral';preview.hidden=true;
     $('regions'+s).append(preview);
     drag={...start,type:'draw',view:s,preview};
   }else if(hit){
     const i=Number(hit.dataset.i);
     drag={...start,type:'move',i,rect:boxes()[i].rect,element:hit,corner:e.target.dataset.corner};
   }else if(mode==='split'&&(scale===1||e.target=== $('divider')||Math.abs(at[0]-cut())*stage.clientWidth<14)){
     drag={...start,type:'wipe',initialSplit:cut()};
   }else if(scale>1){
     drag={...start,type:'pan'};stage.classList.add('moving');
   }
 };
 stage.onpointermove=e=>{
   if(!touches.has(e.pointerId))return;
   const at=xy(e);touches.set(e.pointerId,at);
   if(pinch&&touches.size>=2){
     const f=fingers();zoom(pinch.scale*f.d/pinch.d,f.mid,pinch.origin);return;
   }
   const g=drag;
   if(!g||g.id!==e.pointerId)return;
   if(g.type==='pan')transform(scale,g.dx+at[0]-g.at[0],g.dy+at[1]-g.at[1]);
   // A double-click zooms the feature under the cursor. Only move the
   // divider after a drag, or it would cover that feature on click one.
   if(g.type==='wipe'&&(g.moved||Math.abs(at[0]-g.at[0])*stage.clientWidth>=3)){
     g.moved=true;divider(at[0]);
   }
   if(g.type==='draw'){
     let x=clamp(at[0]);
     if(mode==='split')x=g.view==='A'?Math.min(cut(),x):Math.max(cut(),x);
     g.result=drawRect(g.loc,source([x,clamp(at[1])]));
     g.preview.hidden=false;position(g.preview,g.result);
   }
   if(g.type==='move'){
     const [x,y,w,h]=g.rect,[u,v]=source(at);
     if(g.corner){
       g.result=drawRect([g.corner[0]==='0'?x+w:x,g.corner[1]==='0'?y+h:y],[u,v]);
     }else{
       g.result=[clamp(x+u-g.loc[0],0,1-w),clamp(y+v-g.loc[1],0,1-h),w,h];
     }
     position(g.element,g.result);
   }
 };
 function finish(e){
   if(!touches.delete(e.pointerId))return;
   if(touches.size<2)pinch=null;
   if(!drag||drag.id!==e.pointerId)return;
   const g=drag;drag=null;stage.classList.remove('moving');
   const valid=g.result&&g.result[2]*scale*stage.clientWidth>=5&&g.result[3]*scale*stage.clientHeight>=5;
   if(e.type!=='pointerup'){paint();return}
   if(g.type==='draw'){
     g.preview.remove();
     if(!valid)return;
     const next=[...boxes(),{view:g.view,rect:g.result,sentiment:'neutral',note:''}];
     update({boxes:next});drawing=false;pick(next.length-1);
     editor.scrollIntoView({block:'nearest'});
   }else if(g.type==='move'){
     selected=g.i;
     if(valid)edit({rect:g.result});else pick(g.i);
     editor.scrollIntoView({block:'nearest'});
   }
 }
 stage.onpointerup=stage.onpointercancel=stage.onlostpointercapture=finish;
 function shortcut(e){
   if(e.key==='Escape'&&(drag||drawing||selected>=0)){e.preventDefault();cancel();return true}
   if(e.key==='+'||e.key==='=')$('plus').click();
   else if(e.key==='-')$('minus').click();
   else if(e.key==='0')$('fit').click();
   else if(e.key.toLowerCase()==='d')$('draw').click();
   else return false;
   e.preventDefault();return true;
 }
 return {reset,focus,viewChanged,shortcut};
})();
