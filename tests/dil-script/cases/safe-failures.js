function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const data=__dilSafe(()=>(notDefinedAnywhere.items),undefined)
return __dil.jsx(__dil.Fragment,null,
__dil.jsx("text",{"name":"undefined-data"},__dilSafe(()=>(data.length),"no data")),
__dil.jsx("text",{"name":"null-read"},__dilSafe(()=>(null.x),"null read")),
__dil.jsx("text",{"name":"not-function"},__dilSafe(()=>((5)()),"not a function")),
__dil.jsx("text",{"name":"method-missing"},__dilSafe(()=>([1].nope()),"missing method")),
__dil.jsx("text",{"name":"thrown"},__dilSafe(()=>{throw new Error("boom")},"thrown")),
__dil.jsx("text",{"name":"bad-arg"},__dilSafe(()=>((1).toFixed(500)),"range")),
__dil.jsx("text",{"name":"not-iterable"},__dilSafe(()=>([...undefined]),"spread")),
__dil.jsx("text",{"name":"destructure"},__dilSafe(()=>{const {a}=null;return a},"destructure")),
__dil.jsx("text",{"name":"unknown-genui"},__dilSafe(()=>(GenUI.openWindow("x")),"genui")),
__dil.jsx("text",{"name":"new"},__dilSafe(()=>(new Math.max()),"no constructor")),
__dil.jsx("text",{"name":"json"},__dilSafe(()=>(JSON.parse("{bad")),"bad json")),
__dil.jsx("text",{"name":"ok"},__dilSafe(()=>("fine"),"never")));},{"key":"body:0"}));
