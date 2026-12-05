function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const __dilModelDataBindings=DIL.useAppData((appData)=>appData.opGenui?.modelDataBindings??{});const tasks=__dilSafe(()=>(["Pack","Water","Map"]),undefined)
const [checked,setChecked]=DIL.useState([true,false,false],{key:"checked"})
const [count,setCount]=DIL.useState(0)
const [mode,setMode]=DIL.useState(()=>"list")
return __dil.jsx(__dil.Fragment,null,__dil.jsx("card",{"gap":2},__dil.jsx("row",null,__dil.jsx("title",{"size":"md"},"Trip"),__dil.jsx("spacer",null),__dil.jsx("caption",null,__dilSafe(()=>(checked.filter(Boolean).length),null),"/",__dilSafe(()=>(tasks.length),null))),
__dilSafe(()=>((tasks).map((m,i)=>__dilSafe(()=>(__dil.jsx("checkbox",{"key":i,"checked":checked[i],"onChange":v=>setChecked(old=>old.map((x,j)=>i===j?v:x))},m)),null))),[]),
__dil.jsx("button",{"variant":"outline","block":true,"onClick":()=>GenUI.copy(tasks.filter((_,i)=>checked[i]).join("\n"))},__dil.jsx("icon",{"name":"copy","size":"sm"}),"Copy"),
__dil.jsx("button",{"onClick":()=>setCount(c=>c+1)},"Clicked ",count),
__dil.jsx("button",{"onClick":()=>setMode("list")},"Mode ",mode)));},{"key":"body:0"}));
