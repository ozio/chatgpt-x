function __dilSafe(evaluate,failureValue){try{return evaluate()}catch{return failureValue}}

DIL.render(__dil.jsx(()=>{const __dilConstants=DIL.useConstants();const show=(label,value)=>__dil.jsx("text",{"name":label},typeof value==="string"?value:JSON.stringify(value))
const log = []
for (let i = 0; i < 5; i++) { if (i === 1) continue; if (i === 4) break; log.push(i) }
const closures = []
for (let i = 0; i < 3; i++) closures.push(() => i)
const late = []
for (var j = 0; j < 3; j++) late.push(() => j)
const pairs = []
for (const [k, v] of [["a", 1], ["b", 2]]) pairs.push(k + v)
for (const ch of "hé") pairs.push(ch)
const keys = []
for (const k in {x: 1, y: 2}) keys.push(k)
for (const k in ["p", "q"]) keys.push(k)
let n = 0
while (true) { n++; if (n > 6) break }
let m = 10
do { m-- } while (m > 7)
let nestedBreak = 0
for (const a of [1, 2, 3]) { for (const b of [1, 2, 3]) { if (b === 2) break; nestedBreak += a * b } }
function classify(x) {
  switch (typeof x) {
    case "number":
      if (x < 0) return "negative"
    case "bigint":
      return "numeric"
    case "string": { const label = "text"; return label }
    default:
      return "other"
  }
}
function fact(k) { return k <= 1 ? 1 : k * fact(k - 1) }
const fib = function inner(k) { return k < 2 ? k : inner(k - 1) + inner(k - 2) }
let caught, caughtNoBinding = "no", finalOrder = []
try { null.prop } catch (e) { caught = e instanceof TypeError ? "TypeError" : "other" }
try { throw new RangeError("custom") } catch { caughtNoBinding = "caught" }
function withFinally() { try { finalOrder.push("try"); return "returned" } finally { finalOrder.push("finally") } }
const finallyResult = withFinally()
let thrown
try { try { throw {code: 42} } finally { finalOrder.push("inner") } } catch (e) { thrown = e.code }
let message
try { undefinedFunction() } catch (e) { message = e.message }
let notFunction
try { const o = {}; o.method() } catch (e) { notFunction = e.name + ": " + e.message }
let reassign
try { const c = 1; c = 2 } catch (e) { reassign = e.name }
let errorText
try { throw new Error("plain") } catch (e) { errorText = String(e) }
if (n > 100) { log.push("never") } else if (n === 7) { log.push("seven") } else { log.push("else") }
return __dil.jsx(__dil.Fragment,null,
show("for",log),
show("closures",closures.map(f=>f())),
show("var-closures",late.map(f=>f())),
show("for-of",pairs),
show("for-in",keys),
show("while",[n,m,nestedBreak]),
show("switch",[classify(-1),classify(2),classify("s"),classify(null)]),
show("recursion",[fact(10),fib(15)]),
show("try",[caught,caughtNoBinding,finallyResult,finalOrder,thrown,message,notFunction,reassign,errorText]),
show("block",(()=>{let x=1;{let x=2;x++}return x})()),
__dilSafe(()=>show("safe",missingName.value),show("safe","fallback")));},{"key":"body:0"}));
