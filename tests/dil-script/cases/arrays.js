function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const show=(label,value)=>__dil.jsx("text",{"name":label},typeof value==="string"?value:JSON.stringify(value))
const data = [5, 1, 4, 2, 3]
const items = [{n: "pear", v: 3}, {n: "apple", v: 3}, {n: "fig", v: 1}]
const local = [1, 2]
const pushed = local.push(3, 4)
const popped = local.pop()
const shifted = local.shift()
const unshifted = local.unshift(0)
const spliced = [1, 2, 3, 4, 5]
const removed = spliced.splice(1, 2, "x", "y", "z")
const sortedCopy = data.slice().sort()
const inPlace = [3, 1, 2]
const sortResult = inPlace.sort((a, b) => b - a)
const reversed = [1, 2, 3]
reversed.reverse()
const holes = []
holes[3] = "d"
const truncated = [1, 2, 3, 4]
truncated.length = 2
return __dil.jsx(__dil.Fragment,null,
show("map",data.map((x,i)=>x*i)),
show("filter",[data.filter(x=>x>2),[0,"",null,"a",1,undefined,NaN,[]].filter(Boolean),data.filter((_,i)=>i%2===0)]),
show("join",[data.join(),data.join("-"),[1,[2,[3,null]],undefined].join("+"),["a","b"].join("\n")]),
show("slice",[data.slice(1,3),data.slice(-2),data.slice(2),data.slice(3,1)]),
show("concat",[[1].concat([2,3],4,[[5]]),data]),
show("index",[data.indexOf(4),data.indexOf(9),data.lastIndexOf(3),[NaN].indexOf(NaN),[NaN].includes(NaN),data.includes(2),data.includes(2,4)]),
show("find",[items.find(x=>x.v===3).n,items.findIndex(x=>x.n==="fig"),items.find(x=>x.v>5),items.findIndex(x=>x.v>5),items.findLast(x=>x.v===3).n,items.findLastIndex(x=>x.v===3)]),
show("some-every",[data.some(x=>x>4),data.some(x=>x>5),data.every(x=>x>0),data.every(x=>x>1),[].every(x=>false)]),
show("reduce",[data.reduce((a,b)=>a+b),data.reduce((a,b)=>a+b,10),["a","b","c"].reduceRight((a,b)=>a+b),items.reduce((acc,it)=>({...acc,[it.n]:it.v}),{})]),
show("forEach",(()=>{const out=[];data.forEach((x,i,arr)=>out.push(x+i+arr.length));return out})()),
show("flat",[[1,[2,[3,[4]]]].flat(),[1,[2,[3,[4]]]].flat(2),[1,[2,[3,[4]]]].flat(Infinity),[1,2].flatMap(x=>[x,x*10])]),
show("sort",[sortedCopy,[10,9,1,100].sort(),items.slice().sort((a,b)=>a.v-b.v).map(x=>x.n),sortResult,inPlace,data.toSorted((a,b)=>a-b),data]),
show("reverse",[reversed,data.toReversed(),data]),
show("mutate",[pushed,popped,shifted,unshifted,local,removed,spliced]),
show("holes",[holes.length,holes[0]===undefined,holes]),
show("length",[truncated,truncated.length,[].length]),
show("fill-at",[[0,0,0,0].fill(7,1,3),data.at(-1),data.at(0),data.at(10)]),
show("statics",[Array.isArray(data),Array.isArray("no"),Array.from({length:3}),Array.from({length:3},(_,i)=>i*i),Array.from("abc"),Array.from([1,2],x=>x+1),Array.of(7,8)]),
show("entries",[[...["a","b"].entries()],[...["a","b"].keys()],[...["a","b"].values()],Object.entries({x:1,y:[2]}),Object.keys([4,5]),Object.values({a:"A",b:"B"})]),
show("objects",[Object.assign({a:1},{b:2},null,{a:3}),Object.fromEntries([["k",1],["j",2]]),{a:1}.hasOwnProperty("a"),{a:1}.hasOwnProperty("b")]),
show("nested-render",[[1,2].map(x=>[x,[x]]),Array.from({length:2}).map((_,j)=>j)]),
show("tostring",[String([1,[2,3]]),String([]),String([null]),`${[1,2]}`]));},{"key":"body:0"}));
