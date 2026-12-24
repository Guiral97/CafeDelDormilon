// Supabase falso en memoria para probar las páginas sin la base real
(function(){
  const DB = JSON.parse(localStorage.getItem("mockdb") || "null") || {lotes_pergamino:[], trillas:[], empaques:[], pedidos:[
    {id:"o1", cliente:"Doña Marta", fecha:"2026-12-14", estado:"nuevo", items:[{cant:2,tam:"Libra (500 g)",prod:"Café"}], creado:"2026-12-10"}],
    tostiones:[{id:"t-art-30", lote:30, titulo:"San Luis", fecha:"2026-12-10", tostado_en:"2026-12-10T15:00:00Z", verde_g:2000, tostado_g:1680, origen:"MEDINA", estado:"completa", pedidos:["o1"], fuente:"artisan",
      curva:{u:"C", t:[0,60,120,180,240,300,360,420,480,540,600], bt:[200,105,120,140,155,168,180,190,198,205,212], et:[230,200,205,212,218,222,226,230,233,236,238], ev:{tp:70,dry:270,fcs:480,drop:600}}}]};
  DB.opiniones = DB.opiniones || [];
  const save = () => localStorage.setItem("mockdb", JSON.stringify(DB));
  window.__DB = DB; window.__log = [];
  function Q(t){ this.t = t; this.f = []; this.op = "select"; this.cols = "*"; this.lim = null; this.ord = null; this.single = false; }
  Q.prototype = {
    select(c){ if(this.op==="select") this.cols = c||"*"; return this; },
    order(k,o){ this.ord = [k, o && o.ascending===false]; return this; },
    limit(n){ this.lim = n; return this; },
    eq(k,v){ this.f.push(r=>r[k]===v); return this; },
    neq(k,v){ this.f.push(r=>r[k]!==v); return this; },
    not(k,op,v){ this.f.push(r=>r[k]!=null); return this; },
    maybeSingle(){ this.single = true; return this; },
    insert(row){ this.op = "insert"; this.row = row; return this; },
    upsert(row){ this.op = "upsert"; this.row = row; return this; },
    update(p){ this.op = "update"; this.row = p; return this; },
    delete(){ this.op = "delete"; return this; },
    then(res, rej){ try{ res(this.run()); }catch(e){ rej(e); } },
    run(){
      const T = DB[this.t]; if(!T) return {data:null, error:{message:"relation does not exist"}};
      window.__log.push([this.op, this.t, this.row]);
      if(this.op==="insert"){ [].concat(this.row).forEach(r=>T.push({...r})); save(); return {data:null, error:null}; }
      if(this.op==="upsert"){ [].concat(this.row).forEach(r=>{ const i = T.findIndex(x=>x.id===r.id); if(i>=0) T[i] = {...T[i], ...r}; else T.push({...r}); }); save(); return {data:null, error:null}; }
      let rows = T.filter(r=>this.f.every(f=>f(r)));
      if(this.op==="update"){ rows.forEach(r=>Object.assign(r, this.row)); save(); return {data:null, error:null}; }
      if(this.op==="delete"){ DB[this.t] = T.filter(r=>!rows.includes(r)); save(); return {data:null, error:null}; }
      if(this.ord){ const [k, d] = this.ord; rows = [...rows].sort((a,b)=>{ const x = a[k] ?? "", y = b[k] ?? ""; return (x>y?1:x<y?-1:0)*(d?-1:1); }); }
      if(this.lim) rows = rows.slice(0, this.lim);
      rows = JSON.parse(JSON.stringify(rows));
      return {data: this.single ? (rows[0]||null) : rows, error:null};
    }
  };
  const session = {user:{email:"prueba@dormilon.co"}};
  window.supabase = {createClient(){ return {
    from: t => new Q(t),
    // imita la función lote_publico de supabase/publico.sql
    rpc: async (fn, a) => {
      if(fn==="opinar"){   // como supabase/opiniones.sql
        if(!DB.empaques.some(x=>x.codigo===a.p_codigo)) return {data:false, error:null};
        DB.opiniones.push({id:"op"+Date.now(), codigo:a.p_codigo, estrellas:a.p_estrellas, metodo:a.p_metodo, comentario:a.p_comentario.trim(), creado:new Date().toISOString()}); save();
        return {data:true, error:null};
      }
      if(fn!=="lote_publico") return {data:null, error:{message:"function does not exist"}};
      const e = DB.empaques.find(x=>x.codigo===a.p_codigo); if(!e) return {data:null, error:null};
      const t = (e.tandas||[]).map(o=>DB.tostiones.find(x=>x.id===o.id)).filter(Boolean);
      const pc = DB.trillas.filter(v=>t.some(x=>x.lote_verde===v.codigo)).flatMap(v=>(v.origen||[]).map(o=>o.codigo));
      return {error:null, data:{codigo:e.codigo, presentacion:e.presentacion, molienda:e.molienda, empacado:e.fecha, vence:e.vence,
        tostado: t.map(x=>x.fecha).sort()[0] || null, niveles:[...new Set(t.map(x=>x.nivel).filter(Boolean))],
        origenes: DB.lotes_pergamino.filter(p=>pc.includes(p.codigo)).map(p=>({finca:p.proveedor, municipio:p.municipio, altitud:p.altitud, variedad:p.variedad, proceso:p.proceso}))}};
    },
    auth:{ getSession: async()=>({data:{session}}), onAuthStateChange(){}, signInWithPassword: async()=>({}), signOut: async()=>({}) },
    // canales: los de «broadcast» viajan entre pestañas del mismo navegador (BroadcastChannel); el resto se ignora
    channel(name){
      const hs = [], c = {
        on(type, filt, cb){ if(type==="broadcast") hs.push([filt.event, cb]); return c; },
        subscribe(cb){ if(typeof BroadcastChannel!=="undefined"){ c.bc = new BroadcastChannel("mock-"+name); c.bc.onmessage = m=>hs.forEach(([ev,fn])=>{ if(ev===m.data.event) fn({payload:m.data.payload}); }); } cb && setTimeout(()=>cb("SUBSCRIBED"),0); return c; },
        async send(m){ c.bc && c.bc.postMessage({event:m.event, payload:JSON.parse(JSON.stringify(m.payload))}); return "ok"; }
      };
      return c;
    },
    removeChannel(c){ try{ c.bc && c.bc.close(); }catch{} }
  }; }};
})();
