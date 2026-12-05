function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

const Badge = ({label, tone = "neutral", children}) => __dil.jsx("row", {"gap": 1}, __dil.jsx("icon", {"name": "tag", "color": tone}), __dil.jsx("text", null, label), children)

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const __dilModelDataBindings=DIL.useAppData((appData)=>appData.opGenui?.modelDataBindings??{});const rows=__dilSafe(()=>([{city:"Lisbon",temp:21.5,up:true},{city:"Oslo",temp:-3,up:false},{city:"Quito",temp:14,up:true}]),undefined)
return __dil.jsx(__dil.Fragment,null,__dil.jsx("text",null,__dilConstants["0"],__dil.jsx("bold",null,__dilSafe(()=>(__dil.jsx(Entity,{"value":__dilConstants["1"],"category":"city","__resolutionId":__dilConstants["2"]})),null)),__dilConstants["3"],__dilSafe(()=>(__dil.jsx(Cite,{"refs":__dilConstants["4"],"__resolutionId":__dilConstants["5"]})),null)),
__dil.jsx("title",{"size":"md"},__dilConstants["6"]),
__dil.jsx("table",null,__dil.jsx("table-row",null,__dil.jsx("table-cell",{"header":true},__dil.jsx("text",null,"City")),__dil.jsx("table-cell",{"header":true,"align":"end"},__dil.jsx("text",null,"°C"))),
__dilSafe(()=>((rows).map((r,i)=>__dilSafe(()=>(__dil.jsx("table-row",{"key":i},__dil.jsx("table-cell",null,__dil.jsx("text",null,r.city)),__dil.jsx("table-cell",{"align":"end"},__dil.jsx("text",{"color":r.up?"success":"danger"},__dilSafe(()=>(r.temp.toFixed(1)),null))))),null))),[])),
__dil.jsx("grid",{"columns":3,"gap":2},__dilSafe(()=>((Array.from({length:3})).map((_,j)=>__dilSafe(()=>(__dil.jsx("grid-item",null,__dil.jsx("box",{"width":`${(j+1)*25}%`,"height":8,"background":j===2?"#30a65a":"surface-secondary"}))),null))),[])),
__dil.jsx("svg",{"viewBox":"0 0 100 20","width":100},__dil.jsx("path",{"d":`M${0} 10h${rows.length*10}`,"strokeWidth":1.5,"fill":"none"})),
__dil.jsx(Badge,{"label":"Custom","tone":"success"},__dil.jsx("caption",null,"child")),
__dil.jsx(Badge,{"label":"Plain"}),
__dil.jsx("list",{"marker":"bullet"},null,false,true,undefined,"",[__dil.jsx("list-item",null,"one"),[__dil.jsx("list-item",null,"two")]],0,12.5),
(__dilConstants["8"]==null?__dil.jsx("__chatgptClientDefinedWidget",{"key":"cdw:0","widget":__dilConstants["7"]}):__dilConstants["8"].type==="math"?__dil.jsx("math",{"key":"cdw:0","value":__dilConstants["8"].value}):null),
(__dilConstants["9"]==null?__dil.jsx("__chatgptClientDefinedWidget",{"key":"cdw:1","widget":__dilConstants["7"]}):__dilConstants["9"].type==="math"?__dil.jsx("math",{"key":"cdw:1","value":__dilConstants["9"].value}):null),
__dil.jsx("box",{"flag":true,"off":false,"count":3,"ratio":0.25,"nothing":null,"skipped":undefined,"list":[1,"two",null,undefined],"style":{"inner":{"deep":[true]}},"icon":__dil.jsx("icon",{"name":"star"}),"children":"from-props"}),
__dil.jsx(Link,{"url":"https://example.com/a","__resolutionId":"res-1"},"Example"),
__dil.jsx("text",null,__dilModelDataBindings.price??"no price",", ",__dilSafe(()=>(__dilModelDataBindings.missing.deep),"safe")));},{"key":"body:0"}));
