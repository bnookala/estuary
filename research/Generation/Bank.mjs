// Isolate geometric dependence on the bank, with the graph and grants fixed.
// The survey datum is a proposed straight bearing between inland anchors.
// It stays fixed if the tested river changes.
export function bend(z,delta) {
  return delta*Math.exp(-((z/340)**2))
}
export function westX([x,z,i,bank],local,delta) {
  const w=local?(i===0?1:i===1?.45:0):1
  const inland=-202-.048*z
  return x+(1-w)*(inland-bank)+w*bend(z,delta)
}
