export function walk(port,start,closed) {
  const {nodes,edges}=port,adj=nodes.map(()=>[]),d=nodes.map(()=>Infinity),prev=[],done=new Set()
  for(const [a,b,w,bridge] of edges) {
    if(bridge && bridge===closed)continue
    const len=Math.hypot(nodes[b][0]-nodes[a][0],nodes[b][1]-nodes[a][1])
    adj[a].push([b,len]);adj[b].push([a,len])
  }
  d[start]=0
  // Small static fixture. Use a priority queue for regional routing.
  for(;;){
    let j=-1
    for(let i=0;i<d.length;i++)if(!done.has(i)&&(j===-1||d[i]<d[j]))j=i
    if(j<0||!isFinite(d[j]))break
    done.add(j)
    for(const [k,r] of adj[j])if(d[j]+r<d[k]){d[k]=d[j]+r;prev[k]=j}
  }
  const direct=nodes.map(([x,y])=>Math.hypot(x-nodes[start][0],y-nodes[start][1]))
  return {d,direct,prev}
}
