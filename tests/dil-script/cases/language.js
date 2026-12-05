function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

function area({width, height = 2}, ...rest) { return width * height + rest.length }
function sum(...values) { let total = 0; for (const v of values) total += v; return total }
const twice = (x) => x * 2, square = x => { return x ** 2 }
var legacy = 1

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const __dilModelDataBindings=DIL.useAppData((appData)=>appData.opGenui?.modelDataBindings??{});const show=(label,value)=>__dil.jsx("text",{"name":label},typeof value==="string"?value:JSON.stringify(value))
const [first, , third = "default", ...others] = [1, 2, undefined, 4, 5]
const {name, size: {w, h} = {w: 1, h: 1}, missing = "fallback", ...extra} = {name: "panel", size: {w: 3, h: 4}, color: "red", tone: 2}
const nested = {a: {b: {c: 7}}, list: [10, 20], fn: (n) => n + 1}
let counter = 0; counter += 5; counter -= 1; counter *= 3; counter /= 2; counter %= 4; counter **= 3
let flag = null; flag ??= "set"; let keep = "kept"; keep ||= "other"; let zero = 0; zero &&= 9
let i = 0; const post = i++; const pre = ++i; const down = i--
const key = "dyn"
const computed = {[key + "amic"]: true, 1: "one", "quoted key": 2, shorthand: counter, nested}
return __dil.jsx(__dil.Fragment,null,
show("destructure",[first,third,others]),
show("object-pattern",[name,w,h,missing,extra]),
show("params",[area({width:3}),area({width:3,height:5},1,2),sum(1,2,3,4),twice(21),square(9)]),
show("optional",[nested?.a?.b?.c,nested.x?.y.z,nested.fn?.(1),nested.nope?.(1),nested.list?.[1],__dilModelDataBindings.price]),
show("nullish",[null??"n",undefined??"u",0??"z",""??"e",false??"f"]),
show("ternary",[1<2?"yes":"no",0?"a":""?"b":"c"]),
show("equality",[1==="1",1=="1",null==undefined,null===undefined,0==false,""==0,"a"!=="a",2!=2,NaN===NaN,[1]==1]),
show("logic",[true&&"x",0||"y",!0,!!"",null&&1,"a"||"b"]),
show("arith",[7%3,-7%3,2**10,2**-1,10/4,1/0,-1/0,0.1+0.2,"5"*"2","5"-2,"5"+2,1+null,1+undefined,+"",-"3",+"0x1f"]),
show("compare",[1<2,"a"<"b","B"<"a","10"<"9",10<9,"10"<9,null>=0,undefined<1]),
show("bits",[5&3,5|3,5^3,~5,1<<4,-16>>2,-16>>>28]),
show("typeof",[typeof 1,typeof "s",typeof true,typeof undefined,typeof null,typeof {},typeof [],typeof twice,typeof Math.max,typeof notDeclared]),
show("in",["a" in {a:1},"b" in {a:1},0 in [5],2 in [5],"length" in []]),
show("compound",[counter,flag,keep,zero]),
show("update",[post,pre,down,i]),
show("computed",computed),
show("member",[nested["a"]["b"].c,nested.list[0],nested.list.length,"text"[1],"text".length,__dilConstants["0"],__dilConstants.title]),
show("template",`a${1+1}b${"c"}${[1,2]}${null}${undefined}${{}}${true}\n`),
show("sequence",(counter,legacy,"last")),
show("var",legacy),
show("spread",[...[1,2],...("ab"),Math.max(...[3,9,4]),{...{x:1,y:2},y:3,...null}]),
show("void",[void 0,typeof void 0]),
show("instanceof",[[] instanceof Array,{} instanceof Array,new Error("e") instanceof Error]),
show("delete",(()=>{const o={a:1,b:2};delete o.a;return o})()),
show("arrow-this",({v:5,get(){return [1,2].map((x)=>this.v*x)}}).get()),
show("regexless-division",[10/2/5,(6)/3]));},{"key":"body:0"}));
