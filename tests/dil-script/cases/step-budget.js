function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const spin=__dilSafe(()=>{let n=0;while(true){n++}},0);return __dil.jsx("text",null,spin)},{"key":"body:0"}));
