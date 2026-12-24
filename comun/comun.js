/* Lo que comparten tostar/ y almacen/: conexión a Supabase, sesión y utilidades.
   La sesión es la misma de la app de pedidos (mismo sitio), así que si ya entraste allá, aquí entras solo. */
const SUPABASE_URL = "https://ujpkqkcejchggctibewk.supabase.co";
const SUPABASE_ANON_KEY = "sb_publishable_CATyhK3BlNjLvEDoQXWXbw_oxcPn8GU";
const sb = supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY);
let me = null;
// consulta pública del lote: es la dirección que va en el QR de las bolsas (no la cambies con etiquetas ya pegadas)
const URL_LOTE = "https://guiral97.github.io/CafeDelDormilon/lote/?c=";

const $ = s => document.querySelector(s);
const $$ = s => [...document.querySelectorAll(s)];
const esc = s => String(s ?? "").replace(/[&<>"']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;",'"':"&quot;","'":"&#39;"}[c]));
const ymd = d => `${d.getFullYear()}-${String(d.getMonth()+1).padStart(2,"0")}-${String(d.getDate()).padStart(2,"0")}`;
const today = () => ymd(new Date());
const parseDay = s => { if(!s) return null; const [y,m,d] = s.split("-").map(Number); return new Date(y, m-1, d); };
const daysFrom = s => { const d = parseDay(s); return d ? Math.round((d - parseDay(today())) / 864e5) : null; };
const num = (v, dec=2) => v==null || v==="" || isNaN(+v) ? "—" : (+v).toLocaleString("es-CO", {maximumFractionDigits:dec});
const money = n => n==null ? "—" : new Intl.NumberFormat("es-CO",{style:"currency",currency:"COP",maximumFractionDigits:0}).format(n);
const pct = v => v==null || !isFinite(v) ? "—" : (+v).toLocaleString("es-CO",{maximumFractionDigits:1}) + " %";
const mmss = s => s==null ? "—" : `${Math.floor(s/60)}:${String(Math.floor(s%60)).padStart(2,"0")}`;
const dayLabel = s => { const d = parseDay(s); return d ? d.toLocaleDateString("es-CO",{day:"numeric",month:"short",year:"2-digit"}) : "—"; };
// identificador único (con respaldo si el navegador no da crypto.randomUUID)
const uuid = () => (crypto.randomUUID ? crypto.randomUUID() : "10000000-1000-4000-8000-100000000000".replace(/[018]/g, c => (c ^ crypto.getRandomValues(new Uint8Array(1))[0] & 15 >> c / 4).toString(16)));
const readNum = v => { const n = parseFloat(String(v ?? "").replace(",", ".")); return isFinite(n) ? n : null; };
// frescura en días desde el tueste (la usan lote/ y almacen/; ajusta según tus cataciones)
// reposo: hasta ese día aún suelta gas · punto: hasta ese día está en lo mejor · rico: hasta ese día sigue bien
const VENTANAS = {grano:{reposo:6, punto:30, rico:60}, molido:{reposo:2, punto:15, rico:30}};
// presentaciones de las bolsas: las mismas de los pedidos
const SIZE_OPTS = ["Media libra (250 g)","Libra (500 g)","1 kg","2,5 kg"];
const gramsOf = t => ({"Media libra (250 g)":250,"Libra (500 g)":500,"1 kg":1000,"2,5 kg":2500}[t]
  || (m => m ? Math.round(parseFloat(m[1].replace(",","."))*(m[2].toLowerCase()==="kg"?1000:1)) : 0)(/([\d.,]+)\s*(kg|g)\b/i.exec(t||"")));

let flashT = null;
function flash(msg, ms=3500){
  let el = $("#flash");
  if(!el){ el = document.createElement("div"); el.id = "flash"; el.className = "flash"; el.setAttribute("role","status"); document.body.appendChild(el); }
  el.textContent = msg; el.hidden = false;
  clearTimeout(flashT); flashT = setTimeout(()=>{ el.hidden = true; }, ms);
}

// código siguiente del mes: P-2612-01, P-2612-02…
function nextCode(prefix, fecha, existing){
  const d = parseDay(fecha) || new Date();
  const p = `${prefix}-${String(d.getFullYear()).slice(2)}${String(d.getMonth()+1).padStart(2,"0")}-`;
  let m = 0; existing.forEach(c => { if(c && c.startsWith(p)) m = Math.max(m, parseInt(c.slice(p.length)) || 0); });
  return p + String(m+1).padStart(2,"0");
}

/* Sesión: si no hay, muestra un formulario para entrar con la cuenta de la app */
function requireSession(start){
  let started = false;
  const go = s => { me = s.user.email; if(!started){ started = true; $("#gate")?.remove(); start(); } };
  sb.auth.getSession().then(({data}) => { if(data.session) go(data.session); else showGate(); });
  sb.auth.onAuthStateChange((ev, s) => { if(s){ me = s.user.email; if(ev==="SIGNED_IN") go(s); } if(ev==="SIGNED_OUT") location.reload(); });
  function showGate(){
    const g = document.createElement("div");
    g.id = "gate"; g.className = "gate";
    g.innerHTML = `<form><h1>Café del Dormilón</h1><p class="meta">Entra con la misma cuenta de la app de pedidos.</p>
      <label for="g-email">Correo</label><input id="g-email" type="email" autocomplete="username" required>
      <label for="g-pass">Contraseña</label><input id="g-pass" type="password" autocomplete="current-password" required>
      <button class="btn primary" type="submit">Entrar</button><p class="err" role="alert"></p></form>`;
    document.body.prepend(g);
    g.querySelector("form").onsubmit = async e => {
      e.preventDefault();
      const {error} = await sb.auth.signInWithPassword({email:$("#g-email").value.trim(), password:$("#g-pass").value});
      if(error) g.querySelector(".err").textContent = "Correo o contraseña incorrectos.";
    };
  }
}
