function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const show=(label,value)=>__dil.jsx("text",{"name":label},typeof value==="string"?value:JSON.stringify(value))
const s = "  Hello, World  "
const t = "Привет, мир"
return __dil.jsx(__dil.Fragment,null,
show("case",[t.toUpperCase(),t.toLowerCase(),"ß".toUpperCase(),"İ".length]),
show("trim",[s.trim(),s.trimStart(),s.trimEnd()," x\n".trim()]),
show("slice",[t.slice(0,6),t.slice(-3),t.slice(3,1),"abc".substring(2,0),"abc".substring(-1,2),"abcdef".substr(1,3),"abcdef".substr(-2)]),
show("pad",["7".padStart(3,"0"),"7".padEnd(3),"abc".padStart(2),"5".padStart(6,"ab"),"x".padEnd(4,"")]),
show("split",["a,b,,c".split(","),"abc".split(""),"a b c".split(" ",2),"abc".split(),"".split(","),"a-b".split("-",0)]),
show("search",[t.includes("мир"),t.includes("Мир"),"abc".startsWith("ab"),"abc".startsWith("b",1),"abc".endsWith("bc"),"abc".endsWith("a",1),"banana".indexOf("an"),"banana".indexOf("an",2),"banana".lastIndexOf("an"),"banana".indexOf("x")]),
show("replace",["a-b-c".replace("-","+"),"a-b-c".replaceAll("-","+"),"aaa".replace("a",(m,i)=>m.toUpperCase()+i),"x".replace("x","$&$&"),"abc".replace("","_")]),
show("repeat",["ab".repeat(3),"x".repeat(0)]),
show("chars",["abc".charAt(1),"abc".charAt(9),"abc".charCodeAt(0),"😀".length,"😀".codePointAt(0),"abc".at(-1),"abc"[0],"abc"[5]]),
show("concat",["a".concat("b",1,null),"a"+"b"+1+2,1+2+"a","é".normalize("NFD").length]),
show("compare",["a".localeCompare("b")<0,"b".localeCompare("a")>0,"a".localeCompare("a")]),
show("convert",[String(123),String(null),String(undefined),String(true),String({}),String(1.50),`${-0}`,String(-0)]),
show("json",[JSON.stringify("q\"\n\\"),JSON.stringify({a:[1,"x",null,true],b:undefined,c:()=>1}),JSON.stringify([undefined,NaN]),JSON.stringify({a:{b:1}},null,2),JSON.parse("{\"k\":[1,2,{\"z\":null}]}").k[2],JSON.parse("3")]),
show("iteration",[[..."aé😀"],[..."aé😀"].length]),
show("unicode-escapes",["A\x42\u{1F600}".length,"line\
continued","tab\there"]));},{"key":"body:0"}));
