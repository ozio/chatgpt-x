function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}
function deeper(n){return deeper(n+1)+1}

DIL.render(__dil.jsx(()=>__dil.jsx("text",null,__dilSafe(()=>deeper(0),"caught")),{"key":"body:0"}));
