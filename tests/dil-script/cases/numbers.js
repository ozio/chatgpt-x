function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const show=(label,value)=>__dil.jsx("text",{"name":label},typeof value==="string"?value:JSON.stringify(value))
const values = [0, -0, 1, -1, 0.1 + 0.2, 1 / 3, 123e-20, 1e21, 1.5e300, 2 ** 53, 100, 1e-7, 5e-7, 0.000001, 123456789012345680000, 72 * 2.827, NaN, Infinity, -Infinity, 4500 / 2800 * 100]
return __dil.jsx(__dil.Fragment,null,
show("tostring",values.map(v=>String(v))),
__dil.jsx("text",{"name":"children"},0.5,1e21,-0,NaN,7,-1.25,1/3),
show("toFixed",[(0.5).toFixed(0),(1.5).toFixed(0),(2.5).toFixed(0),(-1.5).toFixed(0),(1.005).toFixed(2),(1.45).toFixed(1),(1.55).toFixed(1),(160.71428571428572).toFixed(1),(123.456).toFixed(5),(0).toFixed(2),(-0.0001).toFixed(2),(1e21).toFixed(2),(999.995).toFixed(2)]),
show("toPrecision",[(123.456).toPrecision(4),(0.00001234).toPrecision(2),(1234567).toPrecision(2),(1).toPrecision(3),(0).toPrecision(2),(99.99).toPrecision(3)]),
show("radix",[(255).toString(16),(-255).toString(2),(35).toString(36),(10).toString()]),
show("locale-ru",[(4500).toLocaleString("ru-RU"),(1234567.891).toLocaleString("ru-RU"),(-1234.5).toLocaleString("ru-RU"),(999).toLocaleString("ru-RU"),(0.5).toLocaleString("ru-RU")]),
show("locale-en",[(1234.5).toLocaleString("en-US"),(1.0005).toLocaleString("en-US"),(0.0005).toLocaleString("en-US"),(1e21).toLocaleString("en-US"),(12345.6789).toLocaleString("en-US",{maximumFractionDigits:1}),(5).toLocaleString("en-US",{minimumFractionDigits:2})]),
show("locale-other",[(1234567.891).toLocaleString("de-DE"),(1234).toLocaleString("es-ES"),(12345).toLocaleString("es-ES"),(1234567.891).toLocaleString("fr-FR"),(1234.5).toLocaleString()]),
show("math",[Math.round(2.5),Math.round(-2.5),Math.round(0.49999999999999994),Math.round(-0.4),Math.floor(-1.5),Math.ceil(1.2),Math.trunc(-4.7),Math.sign(-3),Math.abs(-2),Math.min(3,1,2),Math.max(),Math.min(),Math.max(1,NaN),Math.pow(2,8),Math.sqrt(16),Math.hypot(3,4),Math.PI,Math.E]),
show("math-trig",[Math.sin(0),Math.cos(0),Math.log(Math.E),Math.exp(0),Math.log10(1000),Math.log2(8),Math.atan2(1,1)*4,Math.cbrt(27)]),
show("parse",[parseInt("42px"),parseInt("0x1F"),parseInt("101",2),parseInt("  -7.9"),parseInt("abc"),parseFloat("3.14abc"),parseFloat(".5"),parseFloat("-1e3x"),parseFloat("Infinityx"),Number("12"),Number(""),Number(" 12 "),Number("12px"),Number(null),Number(undefined),Number(true),Number([5]),Number("0b101"),Number("1e3")]),
show("checks",[isNaN("abc"),isNaN("12"),isFinite("12"),isFinite(Infinity),Number.isInteger(5),Number.isInteger(5.5),Number.isInteger("5"),Number.isFinite("5"),Number.isNaN(NaN),Number.isSafeInteger(2**53),Number.MAX_SAFE_INTEGER,Number.EPSILON>0]),
show("boolean",[Boolean(0),Boolean("0"),Boolean([]),Boolean(""),Boolean(NaN),Boolean({})]),
show("constants",[undefined===void 0,null,NaN!==NaN,Infinity>1e308,typeof NaN]),
show("percent",[Math.round(18/24*100)+"%",`${(3/7*100).toFixed(1)}%`]));},{"key":"body:0"}));
