function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const text=__dilSafe(()=>{let s="x";for(let i=0;i<64;i++){s=s+s}return s.length},0);return __dil.jsx("text",null,text)},{"key":"body:0"}));
