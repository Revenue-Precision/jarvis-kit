/* Jarvis landing page: the interactive parts. Plain React.createElement, no build step. */
(function () {
'use strict';
const h = React.createElement;
const MF = "'Geist Mono',ui-monospace,monospace";
const useS = React.useState, useE = React.useEffect, useR = React.useRef;
const SI = (slug) => 'assets/icons/' + slug + '.svg';

function Logo(p) {
  const sz = p.size || 16;
  if (p.slug) return h('img', {src:SI(p.slug), width:sz, height:sz, alt:'', loading:'lazy', style:{display:'block', filter:'invert(1)', opacity:p.op || .85}});
  return h('span', {style:{font:'500 ' + Math.round(sz * 0.7) + 'px/1 ' + MF, color:'var(--accent)'}}, p.glyph);
}

/* ---------- Hero stage ---------- */

const ASKS = [
  {slug:'gmail', agent:'Rascunhos de resposta', from:'Gmail · rascunho', title:'Enviar a resposta à Marta Sousa?', body:'Obrigado, Marta. Quinta-feira às 10:00 dá-me jeito, e levo o orçamento revisto.', verb:'Enviar', done:'Enviado. Registado na cronologia.'},
  {slug:'hubspot', agent:'Rita · Vendas', from:'HubSpot · Padaria Central', title:'Enviar a proposta à Padaria Central?', body:'40 pastéis de nata e 6 bolos-rei por dia, com entrega às 8:00. Preço revisto conforme a reunião de ontem.', verb:'Enviar', done:'Enviada. Negócio actualizado no HubSpot.'},
  {glyph:'rm', agent:'Tarefa em segundo plano', from:'Ficheiros · ~/Trabalho/rascunhos', title:'Apagar 214 rascunhos antigos?', body:'Rascunhos com mais de 90 dias que ninguém voltou a abrir.', verb:'Apagar', done:'Apagados. Registado na cronologia.'}
];
const TOUR = [
  ['today', 'Hoje', 'A página Hoje: o resumo da manhã, a agenda e o que os agentes fizeram'],
  ['agents', 'Agentes', 'O Mapa de Agentes: cada agente, o que fez e quando volta a correr'],
  ['work', 'Trabalho', 'A página Trabalho: pull requests para rever, tarefas prontas a começar e o que aprovou'],
  ['chat', 'Conversa', 'Uma conversa: uma comparação de preços com uma tabela e uma recomendação'],
  ['night', 'Noite', 'A página Noite: a lista de tarefas que o Jarvis trata durante a noite'],
  ['usage', 'Utilização', 'A página Utilização: pedidos, tokens e o custo equivalente pela API']
];
function HeroStage() {
  const [i, setI] = useS(0), [out, setOut] = useS(false), [toast, setToast] = useS(null);
  const [tab, setTab] = useS(0), [auto, setAuto] = useS(true), [seen, setSeen] = useS({0:true});
  const a = ASKS[i % ASKS.length];
  const go = (ok) => { if (out) return; setOut(true); setToast({k:i, t:ok ? a.done : 'Agora não. Fica à sua espera.', ok:ok}); setTimeout(() => { setI(x => x + 1); setOut(false); }, 420); };
  useE(() => { const t = setTimeout(() => go(false), 8000); return () => clearTimeout(t); }, [i]);
  useE(() => {
    if (!auto || matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    const t = setInterval(() => { if (document.visibilityState === 'visible') setTab(x => (x + 1) % TOUR.length); }, 5200);
    return () => clearInterval(t);
  }, [auto]);
  useE(() => { setSeen(s => s[tab] && s[(tab + 1) % TOUR.length] ? s : Object.assign({}, s, {[tab]:true, [(tab + 1) % TOUR.length]:true})); }, [tab]);
  const pick = (k) => { setAuto(false); setTab(k); };
  const onKey = (e) => {
    const d = e.key === 'ArrowRight' ? 1 : e.key === 'ArrowLeft' ? -1 : 0;
    if (!d) return;
    e.preventDefault();
    const k = (tab + d + TOUR.length) % TOUR.length;
    pick(k);
    const btn = e.currentTarget.querySelectorAll('button')[k];
    if (btn) btn.focus();
  };
  return h('div', {style:{position:'relative', textAlign:'left'}},
    h('div', {className:'jv-frame'},
      h('div', {className:'jv-chrome'},
        h('span', {className:'jv-lights', 'aria-hidden':'true'}, ...['#FF5F57', '#FEBC2E', '#28C840'].map((c, k) => h('span', {key:k, style:{background:c}}))),
        h('div', {role:'tablist', 'aria-label':'Páginas do Jarvis Chat', className:'jv-tour-tabs', onKeyDown:onKey},
          ...TOUR.map((t, k) => h('button', {key:t[0], type:'button', role:'tab', id:'jv-tour-' + t[0], 'aria-selected':k === tab, tabIndex:k === tab ? 0 : -1, onClick:() => pick(k)}, t[1]))),
        h('span', {className:'jv-hide-sm', style:{font:'400 11px/1 ' + MF, color:'var(--dim)', whiteSpace:'nowrap'}}, 'dados de exemplo')),
      h('div', {role:'tabpanel', 'aria-labelledby':'jv-tour-' + TOUR[tab][0], style:{position:'relative', aspectRatio:'2000/1200', background:'#F5F5F5'}},
        ...TOUR.map((t, k) => seen[k] ? h('img', {key:t[0], src:'assets/app/' + t[0] + '.webp', alt:k === tab ? t[2] : '', 'aria-hidden':k === tab ? null : 'true', width:2000, height:1200, decoding:'async', style:{position:'absolute', inset:0, width:'100%', height:'100%', display:'block', opacity:k === tab ? 1 : 0, transition:'opacity .5s'}}) : null),
        auto ? h('div', {key:'bar' + tab, 'aria-hidden':'true', style:{position:'absolute', left:0, right:0, bottom:0, height:'2px', background:'var(--accent)', transformOrigin:'left', animation:'jv-progress 5.2s linear both', opacity:.9}}) : null)),
    h('div', {className:'jv-ask'},
      h('div', {key:'card' + i, role:'group', 'aria-label':'Um agente a pedir aprovação', style:{position:'relative', transform:out ? 'translateY(-10px) scale(.97)' : 'none', opacity:out ? 0 : 1, transition:'opacity .4s, transform .4s', animation:'jv-card-in .6s cubic-bezier(.2,.7,.2,1) backwards', background:'rgba(13,24,20,.94)', backdropFilter:'blur(16px)', WebkitBackdropFilter:'blur(16px)', border:'1px solid rgba(34,217,143,.35)', borderRadius:'6px', padding:'20px', boxShadow:'0 40px 80px -24px rgba(0,0,0,.85)', overflow:'hidden', color:'var(--ink)'}},
        h('div', {style:{display:'flex', alignItems:'center', gap:'10px'}},
          h('span', {style:{width:'34px', height:'34px', borderRadius:'10px', background:'rgba(226,240,233,.07)', border:'1px solid var(--line)', display:'grid', placeItems:'center'}}, h(Logo, {slug:a.slug, glyph:a.glyph, size:16})),
          h('span', {style:{display:'flex', flexDirection:'column', gap:'4px', flex:1, minWidth:0}}, h('span', {style:{font:'500 13px/1.2 Geist'}}, a.agent), h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--muted)'}}, a.from)),
          h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--accent)', border:'1px solid rgba(34,217,143,.4)', borderRadius:'999px', padding:'5px 9px', whiteSpace:'nowrap'}}, 'pede primeiro')),
        h('div', {style:{font:'500 clamp(18px,1.6vw,21px)/1.25 Geist', letterSpacing:'-0.025em', margin:'16px 0 10px'}}, a.title),
        h('div', {style:{font:'400 14px/1.5 Geist', color:'var(--muted)', background:'rgba(226,240,233,.04)', border:'1px solid var(--line)', borderRadius:'10px', padding:'12px 14px'}}, a.body),
        h('div', {style:{display:'flex', justifyContent:'flex-end', gap:'8px', marginTop:'16px'}},
          h('button', {type:'button', onClick:() => go(false), style:{font:'600 14px/1 Geist', color:'var(--ink)', background:'transparent', border:'1px solid var(--line-strong)', borderRadius:'999px', padding:'11px 16px', cursor:'pointer'}}, 'Agora não'),
          h('button', {type:'button', onClick:() => go(true), style:{font:'600 14px/1 Geist', color:'var(--on-accent)', background:'var(--accent)', border:0, borderRadius:'999px', padding:'12px 18px', cursor:'pointer'}}, a.verb)),
        h('div', {key:'p' + i, style:{position:'absolute', left:0, right:0, bottom:0, height:'2px', background:'var(--accent)', transformOrigin:'left', animation:'jv-progress 8s linear both', opacity:.8}})),
      h('div', {style:{display:'flex', flexWrap:'wrap', justifyContent:'space-between', gap:'6px 14px', marginTop:'10px', padding:'0 4px', font:'400 11px/1.3 ' + MF, color:'var(--dim)'}}, h('span', null, 'experimente · carregue em ' + a.verb), h('span', null, 'dados de exemplo')),
      toast ? h('div', {key:'t' + toast.k, role:'status', style:{position:'absolute', left:'50%', top:'-46px', transform:'translateX(-50%)', animation:'jv-toast 3s ease both', display:'flex', alignItems:'center', gap:'8px', font:'400 12px/1 ' + MF, color:'var(--ink)', background:'#000', border:'1px solid var(--line-strong)', borderRadius:'999px', padding:'9px 14px', whiteSpace:'nowrap'}}, h('span', {style:{color:toast.ok ? 'var(--accent)' : 'var(--muted)'}}, toast.ok ? '✓' : '→'), toast.t) : null));
}

/* ---------- Marquee ---------- */
const TOOLS = [['gmail', 'Gmail'], [null, 'Outlook'], ['hubspot', 'HubSpot'], ['salesforce', 'Salesforce'], [null, 'Clay'], ['stripe', 'Stripe'], ['slack', 'Slack'], ['notion', 'Notion'], ['github', 'GitHub'], ['vercel', 'Vercel'], ['linear', 'Linear'], ['zendesk', 'Zendesk'], ['shopify', 'Shopify'], ['googledrive', 'Google Drive']];
function Marquee() {
  const item = (t, k) => h('span', {key:k, style:{display:'flex', alignItems:'center', gap:'12px', padding:'0 34px', font:'500 17px/1 Geist', letterSpacing:'-0.02em', color:'var(--muted)', whiteSpace:'nowrap'}}, t[0] ? h(Logo, {slug:t[0], size:22, op:.7}) : h('span', {'aria-hidden':'true', style:{width:'22px', height:'22px', borderRadius:'6px', border:'1.5px solid var(--muted)', display:'grid', placeItems:'center', font:'600 12px/1 Geist', color:'var(--muted)', opacity:.85}}, t[1][0]), t[1]);
  const row = TOOLS.concat(TOOLS);
  return h('div', {role:'list', 'aria-label':'Aplicações com MCP a que o Jarvis se liga', style:{position:'relative', overflow:'hidden', WebkitMaskImage:'linear-gradient(90deg, transparent, #000 12%, #000 88%, transparent)', maskImage:'linear-gradient(90deg, transparent, #000 12%, #000 88%, transparent)'}},
    h('div', {style:{display:'flex', width:'max-content', animation:'jv-marquee 40s linear infinite'}}, ...row.concat(row).map((t, k) => h('span', {key:k, role:k < TOOLS.length ? 'listitem' : null, 'aria-hidden':k < TOOLS.length ? null : 'true'}, item(t, 'i' + k)))));
}

/* ---------- Templates ---------- */
const TPL = [
  {id:'brief', glyph:'08', n:'Resumo da manhã', tr:'horário · manhã', d:'O seu dia numa página: reuniões, email e o que os agentes fizeram durante a noite.', nx:'próximo: amanhã de manhã'},
  {id:'drafts', slug:'gmail', n:'Rascunhos de resposta', tr:'gatilho · email novo', d:'Escreve um rascunho de resposta para ler. É você quem decide o que segue.', nx:'atento à sua caixa de entrada'},
  {id:'slack', slug:'slack', n:'Mensagens do Slack em tarefas', tr:'gatilho · mensagem no Slack', d:'As mensagens que lhe pedem alguma coisa passam a tarefas na sua lista.', nx:'atento ao Slack'},
  {id:'calls', slug:'googlecalendar', n:'Actas de reuniões', tr:'gatilho · fim da reunião', d:'Um resumo curto do que foi dito e do que acontece a seguir.', nx:'depois da próxima reunião'},
  {id:'inbox', glyph:'in', n:'Caixa de entrada em tarefas', tr:'horário', d:'Arruma a caixa de entrada em tarefas organizadas.', nx:'no horário que definir'},
  {id:'wrap', glyph:'18', n:'Fecho do dia', tr:'horário · fim do dia', d:'O que ficou feito hoje e o que continua em aberto.', nx:'próximo: ao fim do dia'}
];
function Routines() {
  const [on, setOn] = useS({brief:true});
  const count = TPL.filter(t => on[t.id]).length;
  return h('div', {style:{display:'flex', flexDirection:'column', gap:'14px'}},
    h('div', {style:{display:'grid', gridTemplateColumns:'repeat(auto-fill,minmax(min(100%,320px),1fr))', gap:'14px'}},
      ...TPL.map(t => {
        const o = !!on[t.id];
        return h('div', {key:t.id, className:'jv-card', style:{position:'relative', border:'1px solid ' + (o ? 'rgba(34,217,143,.45)' : 'var(--line-strong)'), borderRadius:'6px', padding:'20px', display:'flex', flexDirection:'column', gap:'14px', background:o ? 'linear-gradient(160deg, rgba(34,217,143,.12), rgba(34,217,143,.02) 60%)' : 'var(--bg2)', transition:'background .35s, border-color .35s', boxShadow:o ? '0 20px 50px -30px rgba(34,217,143,.6)' : 'none'}},
          h('div', {style:{display:'flex', alignItems:'center', gap:'12px'}},
            h('span', {style:{width:'40px', height:'40px', flex:'none', borderRadius:'11px', border:'1px solid ' + (o ? 'rgba(34,217,143,.5)' : 'var(--line-strong)'), background:'rgba(226,240,233,.03)', display:'grid', placeItems:'center'}}, h(Logo, {slug:t.slug, glyph:t.glyph, size:18})),
            h('span', {style:{flex:1, display:'flex', flexDirection:'column', gap:'6px', minWidth:0}}, h('span', {style:{font:'500 17px/1.25 Geist', letterSpacing:'-0.015em'}}, t.n), h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, t.tr)),
            h('button', {type:'button', role:'switch', 'aria-checked':o, 'aria-label':t.n, onClick:() => setOn(s => Object.assign({}, s, {[t.id]:!s[t.id]})), style:{width:'46px', height:'26px', flex:'none', borderRadius:'999px', border:0, padding:'3px', cursor:'pointer', background:o ? 'var(--accent)' : 'rgba(226,240,233,.16)', transition:'background .25s', boxShadow:o ? '0 0 16px -2px rgba(34,217,143,.7)' : 'none'}},
              h('span', {style:{display:'block', width:'20px', height:'20px', borderRadius:'50%', background:o ? 'var(--on-accent)' : 'var(--ink)', transform:o ? 'translateX(20px)' : 'none', transition:'transform .25s cubic-bezier(.2,.7,.2,1)'}}))),
          h('span', {style:{font:'400 15px/1.5 Geist', color:'var(--muted)'}}, t.d),
          h('span', {key:o ? 'on' : 'off', style:{marginTop:'auto', display:'flex', alignItems:'center', gap:'8px', font:'400 11px/1 ' + MF, color:o ? 'var(--accent)' : 'var(--dim)', animation:'jv-fade .4s both'}}, h('span', {style:{width:'6px', height:'6px', borderRadius:'50%', background:o ? 'var(--accent)' : 'var(--line-strong)', animation:o ? 'jv-blink 1.6s infinite' : 'none'}}), o ? 'ligado · ' + t.nx : 'desligado'));
      })),
    h('div', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, count + ' de 6 ligados'));
}

/* ---------- Timeline ---------- */
const KIND = {
  run:{n:'Execução concluída', c:'#22D98F'}, pr:{n:'Pull request', c:'#7FD8FF'}, alert:{n:'Precisa de si', c:'#F5B26B'}, brief:{n:'Resumo', c:'#C9B6FF'}, chat:{n:'Conversa', c:'#93A9A0'}
};
const TL = [
  {id:1, k:'brief', at:'18:00', tag:'fecho', slug:null, glyph:'18', t:'Fecho do dia', s:'9 feitas, 2 em aberto. Duas encomendas esperam pela sua confirmação.', who:'Fecho do dia', took:'1m 12s', src:[['gmail', 'Gmail'], ['googlecalendar', 'Agenda'], ['hubspot', 'HubSpot']], body:['Nove tarefas concluídas hoje e duas em aberto: o orçamento para a Câmara e uma resposta que espera por si.', 'Amanhã começa com a reunião de arranque às 10:00.']},
  {id:2, k:'alert', at:'17:42', tag:'gmail', slug:'gmail', t:'Resposta escrita, à sua espera', s:'A resposta ao fornecedor está pronta. Nada é enviado sem o seu OK.', who:'Rascunhos de resposta', took:'38s', src:[['gmail', 'Gmail']], body:['O fornecedor pediu para mudar a reunião de quinta-feira. O rascunho aceita as 10:00 e junta o orçamento revisto.', 'Carregue em Enviar no Jarvis, ou edite-o primeiro.']},
  {id:3, k:'pr', at:'16:10', tag:'agente de código', slug:'github', t:'Pull request aberto: novas tentativas de webhook', s:'No seu próprio ramo, jarvis/webhook-retries. Testes a passar. Nunca fez push para o main.', who:'Gil · Código', took:'14m 05s', src:[['github', 'GitHub']], body:['Os webhooks que falham voltam a tentar três vezes, com uma espera crescente. Acrescentou testes para o caso de timeout.', 'O ramo jarvis/webhook-retries está pronto para rever.']},
  {id:4, k:'run', at:'15:15', tag:'facturação', slug:null, glyph:'€', t:'12 lembretes de pagamento preparados', s:'Facturas com mais de 30 dias em atraso, um lembrete por cliente.', who:'Beatriz · Facturação', took:'3m 40s', src:[['stripe', 'Stripe'], ['quickbooks', 'QuickBooks'], ['gmail', 'Gmail']], body:['Doze clientes com facturas em atraso. Cada lembrete leva a factura e o IBAN em anexo.', 'Ficam guardados como rascunhos até os aprovar.']},
  {id:5, k:'run', at:'12:10', tag:'email', slug:'gmail', t:'3 encomendas passaram a tarefas', s:'Duas por email, uma pelo Shopify. Cada uma liga ao pedido original.', who:'Afonso · Operações', took:'22s', src:[['gmail', 'Gmail'], ['shopify', 'Shopify'], ['notion', 'Notion']], body:['Três clientes fizeram encomendas. Cada uma é agora uma tarefa no Notion, ligada ao pedido original.']},
  {id:6, k:'run', at:'11:31', tag:'agenda', slug:'googlecalendar', t:'Acta pronta: reunião de arranque', s:'O que foi dito, o que ficou decidido e quem faz o quê a seguir.', who:'Actas de reuniões', took:'1m 02s', src:[['googlecalendar', 'Agenda']], body:['Quatro decisões e cinco próximos passos, cada um com responsável.', 'Ficou um email de seguimento escrito para ler.']},
  {id:7, k:'chat', at:'09:40', tag:'conversa', slug:null, glyph:'>_', t:'Planear a mudança para a nova base de dados', s:'Respondido pelo Claude. O Auto escolheu-o: o trabalho é difícil.', who:'Jarvis Chat', took:'—', src:[['claude', 'Claude']], body:['Um plano em três fases, com forma de recuar em cada uma. Guardado na conversa para continuar mais tarde.']},
  {id:8, k:'brief', at:'08:05', tag:'resumo', slug:null, glyph:'08', t:'Resumo da manhã', s:'O seu dia numa página: reuniões, email e o que correu durante a noite.', who:'Resumo da manhã', took:'2m 10s', src:[['gmail', 'Gmail'], ['googlecalendar', 'Agenda'], ['slack', 'Slack']], body:['Três reuniões hoje. 14 emails novos, 5 dos quais pedem resposta. Durante a noite correram duas tarefas e ambas terminaram.']}
];
const FILTERS = [['all', 'Tudo'], ['run', 'Execuções'], ['pr', 'PRs'], ['alert', 'Alertas'], ['brief', 'Resumos'], ['chat', 'Conversas']];
function TimelineDemo() {
  const [f, setF] = useS('all'), [sel, setSel] = useS(2);
  const list = TL.filter(x => f === 'all' || x.k === f);
  const cur = TL.find(x => x.id === sel) || list[0] || TL[0];
  const kc = KIND[cur.k];
  return h('div', {style:{borderRadius:'6px', padding:'1px', background:'linear-gradient(180deg, rgba(34,217,143,.4), rgba(226,240,233,.08) 30%, rgba(226,240,233,.05))', boxShadow:'0 50px 100px -50px rgba(0,0,0,.9)'}},
    h('div', {style:{borderRadius:'6px', background:'var(--card)', overflow:'hidden'}},
      h('div', {style:{display:'flex', flexWrap:'wrap', alignItems:'center', gap:'12px 20px', padding:'16px 20px', borderBottom:'1px solid var(--line)'}},
        h('span', {style:{font:'500 16px/1 Geist'}}, 'Cronologia'),
        h('span', {className:'jv-hide-sm', style:{font:'400 13px/1 Geist', color:'var(--dim)', flex:1}}, 'Tudo o que o Jarvis e os seus agentes fizeram, do mais recente para o mais antigo.'),
        h('div', {role:'group', 'aria-label':'Filtrar a cronologia', style:{display:'flex', flexWrap:'wrap', gap:'4px', background:'rgba(226,240,233,.04)', border:'1px solid var(--line)', borderRadius:'10px', padding:'3px'}},
          ...FILTERS.map(([id, n]) => { const c = id === 'all' ? TL.length : TL.filter(x => x.k === id).length; const on = f === id;
            return h('button', {key:id, type:'button', 'aria-pressed':on, onClick:() => { setF(id); const first = TL.find(x => id === 'all' || x.k === id); if (first) setSel(first.id); }, style:{font:'500 12px/1 Geist', color:on ? 'var(--ink)' : 'var(--muted)', background:on ? 'rgba(226,240,233,.10)' : 'transparent', border:0, borderRadius:'7px', padding:'8px 10px', cursor:'pointer', display:'flex', gap:'6px'}}, n, h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, c)); }))),
      h('div', {style:{display:'flex', minHeight:'480px'}},
        h('ol', {style:{flex:'1.3 1 0', minWidth:0, margin:0, padding:'10px', listStyle:'none', display:'flex', flexDirection:'column', gap:'4px'}},
          h('li', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)', padding:'10px 12px 6px'}}, 'Hoje'),
          ...list.map(x => { const on = x.id === cur.id, k = KIND[x.k];
            return h('li', {key:x.id, style:{animation:'jv-drop .35s both'}}, h('button', {type:'button', 'aria-current':on ? 'true' : null, onClick:() => setSel(x.id), style:{width:'100%', textAlign:'left', display:'flex', gap:'14px', alignItems:'flex-start', padding:'12px', borderRadius:'6px', border:'1px solid ' + (on ? 'rgba(34,217,143,.35)' : 'transparent'), background:on ? 'rgba(34,217,143,.07)' : 'transparent', color:'var(--ink)', cursor:'pointer', transition:'background .2s, border-color .2s'}},
              h('span', {style:{flex:'none', width:'40px', font:'400 12px/1.4 ' + MF, color:'var(--dim)', paddingTop:'1px'}}, x.at),
              h('span', {style:{flex:'none', width:'26px', height:'26px', borderRadius:'8px', border:'1px solid var(--line-strong)', display:'grid', placeItems:'center', background:'rgba(226,240,233,.03)'}}, h(Logo, {slug:x.slug, glyph:x.glyph, size:12})),
              h('span', {style:{flex:1, minWidth:0, display:'flex', flexDirection:'column', gap:'5px'}},
                h('span', {style:{display:'flex', gap:'8px', alignItems:'center', font:'400 11px/1 ' + MF}}, h('span', {style:{color:k.c}}, k.n), h('span', {style:{color:'var(--dim)'}}, x.tag)),
                h('span', {style:{font:'500 15px/1.3 Geist', letterSpacing:'-0.01em'}}, x.t),
                h('span', {style:{font:'400 13px/1.45 Geist', color:'var(--muted)', whiteSpace:'nowrap', overflow:'hidden', textOverflow:'ellipsis'}}, x.s)))); })),
        h('aside', {className:'jv-hide-sm', 'aria-label':'Item seleccionado', style:{flex:'1 1 0', minWidth:0, borderLeft:'1px solid var(--line)', padding:'24px', display:'flex', flexDirection:'column', gap:'18px', background:'linear-gradient(180deg, rgba(226,240,233,.02), transparent)'}},
          h('div', {key:'h' + cur.id, style:{display:'flex', flexDirection:'column', gap:'12px', animation:'jv-fade .35s both'}},
            h('span', {style:{alignSelf:'flex-start', display:'flex', alignItems:'center', gap:'8px', font:'400 11px/1 ' + MF, color:kc.c, border:'1px solid ' + kc.c, borderRadius:'999px', padding:'6px 10px', opacity:.95}}, h('span', {style:{width:'6px', height:'6px', borderRadius:'50%', background:kc.c}}), kc.n),
            h('span', {style:{font:'500 24px/1.2 Geist', letterSpacing:'-0.03em'}}, cur.t),
            h('div', {style:{display:'grid', gridTemplateColumns:'auto 1fr', gap:'8px 16px', font:'400 12px/1.4 ' + MF}},
              h('span', {style:{color:'var(--dim)'}}, 'agente'), h('span', {style:{color:'var(--ink)'}}, cur.who),
              h('span', {style:{color:'var(--dim)'}}, 'às'), h('span', {style:{color:'var(--ink)'}}, 'hoje ' + cur.at),
              h('span', {style:{color:'var(--dim)'}}, 'demorou'), h('span', {style:{color:'var(--ink)'}}, cur.took)),
            ...cur.body.map((p, j) => h('p', {key:j, style:{margin:0, font:'400 15px/1.55 Geist', color:'var(--muted)'}}, p))),
          h('div', {style:{display:'flex', flexDirection:'column', gap:'10px', marginTop:'auto'}},
            h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, 'Fontes'),
            h('div', {style:{display:'flex', flexWrap:'wrap', gap:'6px'}}, ...cur.src.map((s, j) => h('span', {key:j, style:{display:'flex', alignItems:'center', gap:'7px', font:'400 12px/1 Geist', color:'var(--muted)', border:'1px solid var(--line-strong)', borderRadius:'999px', padding:'7px 11px'}}, h(Logo, {slug:s[0], size:12}), s[1]))),
            h('div', {style:{display:'flex', gap:'8px', marginTop:'8px'}},
              h('span', {style:{font:'600 13px/1 Geist', color:'var(--on-accent)', background:'var(--accent)', borderRadius:'999px', padding:'10px 14px'}}, cur.k === 'alert' ? 'Rever' : 'Abrir relatório'),
              h('span', {style:{font:'600 13px/1 Geist', color:'var(--ink)', border:'1px solid var(--line-strong)', borderRadius:'999px', padding:'9px 14px'}}, 'Correr de novo')))))));
}

/* ---------- Model router ---------- */
const MSGS = [
  {t:'Mudar o nome a 40 capturas de ecrã pela data', s:'renomear 40 capturas', to:'local', why:'fácil'},
  {t:'Reorganizar o módulo de facturação e abrir um pull request', s:'reorganizar facturação', to:'claude', why:'difícil'},
  {t:'Resumir esta troca de emails em três linhas', s:'resumir emails', to:'local', why:'fácil'},
  {t:'Comparar estes três contratos de fornecedores', s:'comparar 3 contratos', to:'gemini', why:'difícil'},
  {t:'Ler o meu recibo de vencimento e listar os descontos', s:'ler um recibo', to:'local', why:'privado'},
  {t:'Planear a mudança para a nova base de dados', s:'planear migração', to:'claude', why:'difícil'},
  {t:'Corrigir as gralhas deste parágrafo', s:'corrigir gralhas', to:'local', why:'fácil'},
  {t:'Escrever o relatório para a administração a partir das minhas notas', s:'relatório à administração', to:'claude', why:'difícil'},
  {t:'Traduzir as notas da versão para inglês', s:'traduzir notas', to:'local', why:'fácil'}
];
const LANES = [{id:'local', n:'Neste computador', sub:'modelo local'}, {id:'claude', n:'Claude', sub:'através do Claude Code', slug:'claude'}, {id:'gemini', n:'Gemini', sub:'através do Antigravity', slug:'googlegemini'}];
const zero = () => ({c:{local:0, claude:0, gemini:0}, rec:{local:[], claude:[], gemini:[]}, n:0});
function RouterBlock() {
  const [s, setS] = useS(Object.assign({i:0}, zero()));
  const ref = useR(), vis = useR(false);
  useE(() => {
    const io = new IntersectionObserver(e => { vis.current = e[0].isIntersecting; }, {threshold:.2});
    io.observe(ref.current);
    const t = setInterval(() => { if (!vis.current) return; setS(p => {
      const m = MSGS[p.i % MSGS.length];
      if (p.n >= 27) return Object.assign({i:p.i + 1}, zero());
      return {i:p.i + 1, n:p.n + 1, c:Object.assign({}, p.c, {[m.to]:p.c[m.to] + 1}), rec:Object.assign({}, p.rec, {[m.to]:[{k:p.n, s:m.s}].concat(p.rec[m.to]).slice(0, 3)})};
    }); }, 2800);
    return () => { clearInterval(t); io.disconnect(); };
  }, []);
  const cur = MSGS[s.i % MSGS.length];
  const total = Math.max(1, s.n), cl = s.c.claude;
  const panel = {border:'1px solid var(--line-strong)', borderRadius:'6px', padding:'clamp(20px,2.6vw,28px)', background:'linear-gradient(180deg, rgba(226,240,233,.04), rgba(226,240,233,.01))', display:'flex', flexDirection:'column', gap:'20px', minWidth:0};
  const meter = (logo, name, sub, pct, right) => h('div', {style:{display:'flex', flexDirection:'column', gap:'8px'}},
    h('div', {style:{display:'flex', alignItems:'center', gap:'10px'}}, logo, h('span', {style:{font:'500 16px/1 Geist'}}, name), h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)', flex:1, whiteSpace:'nowrap', overflow:'hidden', textOverflow:'ellipsis'}}, sub), h('span', {style:{font:'400 12px/1 ' + MF, color:'var(--ink)', fontVariantNumeric:'tabular-nums'}}, right)),
    pct == null ? null : h('div', {style:{height:'8px', background:'var(--line)', borderRadius:'999px', overflow:'hidden'}}, h('div', {style:{height:'100%', width:pct + '%', background:'linear-gradient(90deg, #0A8656, #22D98F)', borderRadius:'999px', transition:'width .8s cubic-bezier(.2,.7,.2,1)'}})));
  const scaleBar = (lab, v, max, fill) => h('div', {style:{display:'grid', gridTemplateColumns:'96px minmax(0,1fr) 28px', alignItems:'center', gap:'10px'}},
    h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--muted)'}}, lab),
    h('div', {style:{height:'22px', border:'1px solid var(--line-strong)', borderRadius:'6px', position:'relative', overflow:'hidden'}}, h('div', {style:{position:'absolute', left:0, top:0, bottom:0, width:(max ? v / max * 100 : 0) + '%', background:fill, transition:'width .8s cubic-bezier(.2,.7,.2,1)'}})),
    h('span', {style:{font:'400 12px/1 ' + MF, color:'var(--ink)', textAlign:'right', fontVariantNumeric:'tabular-nums'}}, v));
  return h('div', {ref:ref, style:{display:'flex', flexWrap:'wrap', gap:'16px', alignItems:'stretch'}},
    h('div', {style:Object.assign({flex:'1.45 1 520px'}, panel)},
      h('div', {style:{display:'flex', justifyContent:'space-between', gap:'12px', font:'400 12px/1 ' + MF, color:'var(--muted)'}}, h('span', {style:{display:'flex', alignItems:'center', gap:'8px'}}, h('span', {style:{width:'7px', height:'7px', borderRadius:'50%', background:'var(--accent)', boxShadow:'0 0 8px var(--accent)', animation:'jv-blink 1.4s infinite'}}), 'auto · um modelo por mensagem'), h('span', {style:{color:'var(--dim)'}}, 'mensagens de exemplo')),
      h('div', {style:{display:'flex', alignItems:'center', gap:'12px', border:'1px solid var(--line-strong)', borderRadius:'6px', padding:'16px', background:'var(--bg)', minHeight:'24px'}},
        h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)', flex:'none'}}, 'você'),
        h('span', {key:'m' + s.i, style:{font:'400 17px/1.35 Geist', color:'var(--ink)', animation:'jv-typein 1s steps(32) both', minWidth:0}}, cur.t),
        h('span', {style:{width:'2px', height:'20px', background:'var(--accent)', animation:'jv-blink 1s infinite', flex:'none'}})),
      h('div', {key:'d' + s.i, style:{display:'flex', alignItems:'center', gap:'8px', flexWrap:'wrap', font:'400 12px/1 ' + MF, color:'var(--muted)', animation:'jv-fade .35s 1s both'}},
        h('span', {style:{color:'var(--on-accent)', background:'var(--accent)', borderRadius:'999px', padding:'6px 10px'}}, 'auto'), '→ ' + cur.why + ' →', h('span', {style:{color:'var(--ink)'}}, LANES.find(l => l.id === cur.to).n)),
      h('div', {style:{display:'grid', gridTemplateColumns:'repeat(auto-fit,minmax(150px,1fr))', gap:'10px'}},
        ...LANES.map(l => { const d = l.id === cur.to; return h('div', {key:l.id, style:{border:'1px solid ' + (d ? 'rgba(34,217,143,.6)' : 'var(--line-strong)'), background:d ? 'var(--fill)' : 'transparent', boxShadow:d ? '0 0 40px -16px rgba(34,217,143,.7)' : 'none', borderRadius:'6px', padding:'14px', display:'flex', flexDirection:'column', gap:'10px', minHeight:'170px', transition:'all .35s ' + (d ? '1s' : '0s')}},
          h('div', {style:{display:'flex', alignItems:'center', gap:'8px'}}, l.slug ? h(Logo, {slug:l.slug, size:14}) : h('span', {style:{width:'14px', height:'14px', borderRadius:'4px', background:'var(--fill)', border:'1px solid var(--accent-ink)'}}), h('span', {style:{display:'flex', flexDirection:'column', gap:'4px'}}, h('span', {style:{font:'500 15px/1.2 Geist'}}, l.n), h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, l.sub))),
          h('span', {style:{font:'500 36px/1 Geist', letterSpacing:'-0.03em', fontVariantNumeric:'tabular-nums', color:d ? 'var(--accent)' : 'var(--ink)', transition:'color .35s'}}, s.c[l.id]),
          h('div', {style:{display:'flex', flexDirection:'column', gap:'5px'}}, ...s.rec[l.id].map((r, j) => h('span', {key:r.k, style:{font:'400 11px/1.2 ' + MF, color:'var(--muted)', border:'1px solid var(--line)', borderRadius:'6px', padding:'5px 7px', whiteSpace:'nowrap', overflow:'hidden', textOverflow:'ellipsis', animation:j === 0 ? 'jv-drop .45s both' : 'none', background:'var(--bg)'}}, r.s)))); }))),
    h('div', {style:Object.assign({flex:'1 1 340px'}, panel)},
      h('div', {style:{display:'flex', justifyContent:'space-between', gap:'12px', font:'400 12px/1 ' + MF, color:'var(--muted)'}}, h('span', null, 'os seus planos · esta sessão'), h('span', {style:{color:'var(--dim)'}}, 'exemplo')),
      meter(h(Logo, {slug:'claude', size:18}), 'Claude', 'janela de 5 horas', Math.min(96, 12 + cl * 6), Math.min(96, 12 + cl * 6) + '%'),
      meter(h(Logo, {slug:'googlegemini', size:18}), 'Gemini', 'limite do grupo de modelos', Math.min(96, 8 + s.c.gemini * 8), Math.min(96, 8 + s.c.gemini * 8) + '%'),
      meter(h('span', {style:{width:'18px', height:'18px', borderRadius:'4px', background:'var(--fill)', border:'1px solid var(--accent-ink)', display:'block'}}), 'Local', 'sem limite de plano', null, s.c.local + ' respondidas'),
      h('div', {style:{borderTop:'1px solid var(--line)', paddingTop:'18px', display:'flex', flexDirection:'column', gap:'10px'}},
        h('div', {style:{display:'flex', justifyContent:'space-between', font:'400 11px/1 ' + MF, color:'var(--dim)'}}, h('span', null, 'mensagens que usaram o Claude'), h('span', null, 'à escala')),
        scaleBar('com auto', cl, total, 'linear-gradient(90deg, #0A8656, #22D98F)'),
        scaleBar('tudo no Claude', s.n, total, 'repeating-linear-gradient(135deg,var(--line-strong) 0 1px,transparent 1px 7px)')),
      h('p', {style:{margin:'auto 0 0', font:'500 18px/1.35 Geist', letterSpacing:'-0.015em'}}, 'O mesmo trabalho, menos mensagens no Claude. ', h('span', {style:{color:'var(--muted)'}}, 'Os seus limites duram mais.'))));
}

/* ---------- Installer ---------- */
/* The install lines come from /api/subscribe once the visitor gives an email address (see site/api/subscribe.js). */
const REQ = {mac:'macOS 13 ou posterior · Apple Silicon (M1 ou mais recente) · Homebrew', linux:'Omarchy (Arch com Hyprland)', win:'Windows 10 (1809) ou 11 · Git para Windows', cloud:'em breve'};
/* What each install needs and its steps, shown under the form and under the line: the same facts as README.md. */
const HOW = {"mac": {"need": "macOS 13 ou posterior, num Mac com Apple Silicon (M1 ou mais recente), e uma conta Claude paga (Pro, Max ou Team). Cerca de meia hora, quase toda à espera de descargas.", "steps": ["Abra o Terminal: prima ⌘ Espaço, escreva Terminal e prima Enter.", "Cole a linha de instalação e prima Enter. Se o Homebrew faltar, o instalador mostra a linha para o instalar: corra-a e repita.", "Responda a duas perguntas: o seu nome e, numa linha, o que faz.", "Abre-se uma janela chamada Jarvis. Permita as três coisas que o macOS pede e entre no Claude, um botão para cada."]}, "linux": {"need": "Omarchy (Arch com Hyprland) e uma conta Claude paga (Pro, Max ou Team). Noutras distribuições de Linux o instalador pára e avisa: ainda não são suportadas.", "steps": ["Abra um terminal.", "Cole a linha de instalação e prima Enter.", "Responda a duas perguntas: o seu nome e, numa linha, o que faz.", "Corra claude e entre com a sua conta Claude. Depois corra jarvis para abrir o Jarvis."]}, "win": {"need": "Windows 10 (1809) ou Windows 11, o Git para Windows já instalado, e uma conta Claude paga (Pro, Max ou Team). Não precisa de direitos de administrador.", "steps": ["Abra o PowerShell: prima a tecla Windows, escreva PowerShell e prima Enter.", "Cole a linha de instalação e prima Enter. O instalador junta o Python e o jq se faltarem e faz algumas perguntas. Diga que sim ao Jarvis Chat.", "Instale o Claude Code e entre com a sua conta: irm https://claude.ai/install.ps1 | iex e depois claude, uma vez.", "Abra o Jarvis Chat no menu Iniciar. Se o SmartScreen aparecer, escolha Mais informações e depois Executar mesmo assim."]}};
const GATE_KEY = 'jv-install';
const REPO_URL = 'https://github.com/Revenue-Precision/jarvis-kit';
const GATE_ERR = {invalid:'Esse endereço não parece válido. Confirme e tente outra vez.', later:'Não foi possível agora. Tente outra vez daqui a pouco.'};
function Installer() {
  const [os, setOs] = useS('mac'), [copied, setCopied] = useS(false);
  const [cmds, setCmds] = useS(null), [email, setEmail] = useS(''), [trap, setTrap] = useS(''), [busy, setBusy] = useS(false), [err, setErr] = useS(null), [fresh, setFresh] = useS(false);
  const tR = useR();
  useE(() => { try { const s = JSON.parse(localStorage.getItem(GATE_KEY) || 'null'); if (s && s.mac && s.linux && s.win) setCmds(s); } catch (e) {} }, []);
  const copy = () => { if (navigator.clipboard) navigator.clipboard.writeText(cmds[os]).catch(() => {}); setCopied(true); clearTimeout(tR.current); tR.current = setTimeout(() => setCopied(false), 1600); };
  const ask = ev => {
    ev.preventDefault(); if (busy) return;
    setBusy(true); setErr(null);
    fetch('/api/subscribe', {method:'POST', headers:{'Content-Type':'application/json'}, body:JSON.stringify({email:email, os:os, website:trap, lang:window.JV_LANG === 'en' ? 'en' : 'pt'})})
      .then(r => r.json().catch(() => ({})).then(d => {
        if (r.ok && d.ok && d.commands) { setCmds(d.commands); setFresh(true); try { localStorage.setItem(GATE_KEY, JSON.stringify(d.commands)); } catch (e) {} }
        else setErr(GATE_ERR[d.error] || GATE_ERR.later);
      }))
      .catch(() => setErr(GATE_ERR.later))
      .then(() => setBusy(false));
  };
  const tabs = [['mac', 'Mac', 'apple'], ['linux', 'Linux', 'linux'], ['win', 'Windows', null], ['cloud', 'Nuvem', null]];
  const gate = h('form', {role:'tabpanel', onSubmit:ask, noValidate:true, style:{display:'flex', flexDirection:'column', gap:'14px', padding:'26px 20px 24px 24px'}},
    h('label', {htmlFor:'jv-email', style:{font:'500 18px/1.3 Geist', letterSpacing:'-0.02em'}}, 'Diga-nos o seu email e abrimos o repositório no GitHub, com a linha de instalação.'),
    h('div', {style:{display:'flex', flexWrap:'wrap', gap:'10px'}},
      h('input', {id:'jv-email', type:'email', name:'email', required:true, autoComplete:'email', inputMode:'email', placeholder:'nome@empresa.pt', value:email, onChange:e => { setEmail(e.target.value); setErr(null); }, 'aria-invalid':err ? 'true' : 'false', 'aria-describedby':'jv-email-note', style:{flex:'1 1 260px', minWidth:0, font:'400 16px/1.2 Geist', color:'var(--ink)', background:'rgba(226,240,233,.05)', border:'1px solid ' + (err ? 'var(--soon)' : 'var(--line-strong)'), borderRadius:'999px', padding:'13px 18px', outlineOffset:'2px'}}),
      h('input', {type:'text', name:'website', tabIndex:-1, autoComplete:'off', 'aria-hidden':'true', value:trap, onChange:e => setTrap(e.target.value), style:{position:'absolute', left:'-9999px', width:'1px', height:'1px', opacity:0}}),
      h('button', {type:'submit', disabled:busy, className:'jv-btn', style:{flex:'none', font:'600 15px/1 Geist', color:'var(--on-accent)', background:'var(--accent)', border:0, borderRadius:'999px', padding:'14px 22px', cursor:busy ? 'default' : 'pointer', opacity:busy ? .7 : 1, whiteSpace:'nowrap'}}, busy ? 'A confirmar…' : 'Continuar')),
    h('span', {id:'jv-email-note', role:err ? 'alert' : null, style:{font:'400 13px/1.5 Geist', color:err ? 'var(--soon)' : 'var(--dim)'}}, err || 'Enviamos-lhe a ligação e a linha por email e, de vez em quando, novidades do Jarvis. Pode sair quando quiser.'));
  const line = cmds ? h('div', {role:'tabpanel', style:{display:'flex', flexDirection:'column', gap:'14px', padding:'26px 20px 26px 24px'}},
    h('div', {style:{display:'flex', alignItems:'center', gap:'12px 18px', flexWrap:'wrap'}},
      h('a', {href:REPO_URL + (os === 'win' ? '/tree/windows' : '') + '#readme', target:'_blank', rel:'noopener', className:'jv-btn', style:{flex:'none', font:'600 15px/1 Geist', color:'var(--on-accent)', background:'var(--accent)', textDecoration:'none', borderRadius:'999px', padding:'14px 22px', whiteSpace:'nowrap'}}, 'Abrir o repositório no GitHub ↗'),
      h('span', {style:{flex:'1 1 240px', font:'400 14px/1.5 Geist', color:'var(--muted)'}}, 'O guia de instalação está na primeira página do repositório. Ou cole já a linha abaixo.')),
    h('div', {style:{display:'flex', alignItems:'center', gap:'14px', flexWrap:'wrap'}},
      h('code', {key:os, style:{flex:'1 1 360px', minWidth:0, font:'400 14px/1.7 ' + MF, color:'var(--ink)', wordBreak:'break-all', animation:'jv-fade .3s both'}}, h('span', {style:{color:'var(--accent)', userSelect:'none'}}, os === 'win' ? '> ' : '$ '), cmds[os]),
      h('button', {type:'button', onClick:copy, style:{flex:'none', display:'flex', alignItems:'center', gap:'8px', font:'500 13px/1 Geist', color:copied ? 'var(--on-accent)' : 'var(--ink)', background:copied ? 'var(--accent)' : 'rgba(226,240,233,.06)', border:'1px solid ' + (copied ? 'var(--accent)' : 'var(--line-strong)'), borderRadius:'999px', padding:'11px 16px', cursor:'pointer', transition:'all .2s'}}, copied ? '✓ Copiado' : 'Copiar')),
    os === 'win' ? h('span', {style:{font:'400 13px/1.5 Geist', color:'var(--dim)'}}, 'No PowerShell. A primeira versão para Windows traz os agentes, as rotinas, a voz e o Jarvis Chat.') : null,
    fresh ? h('span', {role:'status', style:{font:'400 13px/1.5 Geist', color:'var(--accent)'}}, 'Obrigado. Enviámos a ligação e esta linha para o seu email.') : null) : null;
  const how = HOW[os] ? h('div', {style:{display:'flex', flexWrap:'wrap', gap:'20px 40px', padding:'22px 24px 26px', borderTop:'1px solid var(--line)'}},
    h('div', {style:{flex:'1 1 240px', display:'flex', flexDirection:'column', gap:'8px'}},
      h('span', {style:{font:'500 12px/1 ' + MF, color:'var(--dim)'}}, 'O que precisa'),
      h('span', {style:{font:'400 15px/1.55 Geist', color:'var(--muted)'}}, HOW[os].need)),
    h('div', {style:{flex:'2 1 380px', display:'flex', flexDirection:'column', gap:'8px'}},
      h('span', {style:{font:'500 12px/1 ' + MF, color:'var(--dim)'}}, 'Como instalar'),
      h('ol', {style:{margin:0, padding:0, listStyle:'none', display:'flex', flexDirection:'column', gap:'8px'}},
        ...HOW[os].steps.map((t, i) => h('li', {key:os + i, style:{display:'flex', gap:'12px', font:'400 15px/1.55 Geist', color:'var(--muted)'}},
          h('span', {'aria-hidden':'true', style:{flex:'none', width:'18px', font:'500 12px/1.9 ' + MF, color:'var(--accent)'}}, String(i + 1)), h('span', null, t)))))) : null;
  return h('div', {style:{borderRadius:'6px', padding:'1px', background:'var(--line-strong)'}},
    h('div', {style:{borderRadius:'6px', background:'#050908', overflow:'hidden'}},
      h('div', {style:{display:'flex', flexWrap:'wrap', alignItems:'center', gap:'12px', padding:'12px 14px', borderBottom:'1px solid var(--line)'}},
        h('div', {role:'tablist', 'aria-label':'Onde quer correr o Jarvis', style:{display:'flex', flexWrap:'wrap', gap:'4px'}},
          ...tabs.map(([id, n, slug]) => { const on = os === id; return h('button', {key:id, type:'button', role:'tab', 'aria-selected':on, onClick:() => { setOs(id); setCopied(false); }, style:{display:'flex', alignItems:'center', gap:'8px', font:'500 14px/1 Geist', color:on ? 'var(--ink)' : 'var(--muted)', background:on ? 'rgba(226,240,233,.08)' : 'transparent', border:'1px solid ' + (on ? 'var(--line-strong)' : 'transparent'), borderRadius:'10px', padding:'9px 14px', cursor:'pointer'}}, slug ? h(Logo, {slug:slug, size:14, op:on ? .9 : .6}) : null, n); })),
        h('span', {style:{flex:1}}),
        h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, REQ[os])),
      os === 'cloud'
        ? h('div', {role:'tabpanel', style:{padding:'32px 24px', display:'flex', flexWrap:'wrap', alignItems:'center', gap:'16px 24px'}}, h('span', {style:{flex:'1 1 360px', display:'flex', flexDirection:'column', gap:'8px'}}, h('span', {style:{font:'500 18px/1.3 Geist'}}, 'A nuvem Jarvis está a caminho.'), h('span', {style:{font:'400 15px/1.5 Geist', color:'var(--muted)'}}, 'Sem nada para instalar: cada agente tem o seu próprio computador na nuvem e continua a trabalhar com o seu portátil fechado.')))
        : h('div', null, cmds ? line : gate, how)));
}

/* ---------- Onde corre: portátil fechado ---------- */
const PLACES = [
  {id:'local', n:'No seu computador', sub:'Mac, Linux e Windows', tag:'disponível'},
  {id:'server', n:'No seu servidor', sub:'uma linha por SSH', tag:'em breve'},
  {id:'cloud', n:'Na nuvem Jarvis', sub:'um computador por agente', tag:'em breve'}
];
const CREW = [
  {n:'Rita', r:'Vendas', job:'a seguir 4 contactos novos'},
  {n:'Duarte', r:'Apoio ao cliente', job:'a responder a tickets no Zendesk'},
  {n:'Beatriz', r:'Facturação', job:'a preparar lembretes'}
];
function RunWhere() {
  const [where, setWhere] = useS('cloud'), [closed, setClosed] = useS(true);
  const paused = closed && where === 'local';
  const panel = {border:'1px solid var(--line-strong)', borderRadius:'6px', padding:'clamp(20px,2.6vw,28px)', background:'linear-gradient(180deg, rgba(226,240,233,.04), rgba(226,240,233,.01))', display:'flex', flexDirection:'column', gap:'18px', minWidth:0};
  return h('div', {style:{display:'flex', flexWrap:'wrap', gap:'16px', alignItems:'stretch'}},
    h('div', {style:Object.assign({flex:'1 1 360px'}, panel)},
      h('div', {style:{display:'flex', justifyContent:'space-between', gap:'12px', font:'400 12px/1 ' + MF, color:'var(--muted)'}}, h('span', null, 'onde vivem os agentes'), h('span', {style:{color:'var(--dim)'}}, 'experimente')),
      h('div', {role:'radiogroup', 'aria-label':'Onde vivem os agentes', style:{display:'flex', flexDirection:'column', gap:'8px'}},
        ...PLACES.map(p => { const on = where === p.id; return h('button', {key:p.id, type:'button', role:'radio', 'aria-checked':on, onClick:() => setWhere(p.id), style:{display:'flex', alignItems:'center', gap:'14px', textAlign:'left', padding:'14px 16px', borderRadius:'6px', border:'1px solid ' + (on ? 'rgba(34,217,143,.55)' : 'var(--line-strong)'), background:on ? 'var(--fill)' : 'transparent', color:'var(--ink)', cursor:'pointer', transition:'background .25s, border-color .25s'}},
          h('span', {style:{width:'18px', height:'18px', flex:'none', borderRadius:'50%', border:'1.5px solid ' + (on ? 'var(--accent)' : 'var(--muted)'), display:'grid', placeItems:'center'}}, on ? h('span', {style:{width:'8px', height:'8px', borderRadius:'50%', background:'var(--accent)'}}) : null),
          h('span', {style:{flex:1, display:'flex', flexDirection:'column', gap:'5px', minWidth:0}}, h('span', {style:{font:'500 16px/1.2 Geist'}}, p.n), h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--dim)'}}, p.sub)),
          h('span', {style:{flex:'none', font:'500 11px/1 ' + MF, color:p.tag === 'disponível' ? 'var(--accent)' : 'var(--soon)', border:'1px solid ' + (p.tag === 'disponível' ? 'rgba(34,217,143,.45)' : 'rgba(245,178,107,.5)'), borderRadius:'999px', padding:'5px 9px'}}, p.tag)); })),
      h('div', {style:{display:'flex', alignItems:'center', gap:'14px', borderTop:'1px solid var(--line)', paddingTop:'18px'}},
        h('span', {style:{flex:1, display:'flex', flexDirection:'column', gap:'5px'}}, h('span', {style:{font:'500 16px/1.2 Geist'}}, 'Fechar o portátil'), h('span', {style:{font:'400 12px/1.4 Geist', color:'var(--muted)'}}, 'São 19:30. Vai para casa.')),
        h('button', {type:'button', role:'switch', 'aria-checked':closed, 'aria-label':'Fechar o portátil', onClick:() => setClosed(c => !c), style:{width:'46px', height:'26px', flex:'none', borderRadius:'999px', border:0, padding:'3px', cursor:'pointer', background:closed ? 'var(--accent)' : 'rgba(226,240,233,.16)', transition:'background .25s'}},
          h('span', {style:{display:'block', width:'20px', height:'20px', borderRadius:'50%', background:closed ? 'var(--on-accent)' : 'var(--ink)', transform:closed ? 'translateX(20px)' : 'none', transition:'transform .25s cubic-bezier(.2,.7,.2,1)'}})))),
    h('div', {style:Object.assign({flex:'1.3 1 440px'}, panel)},
      h('div', {style:{display:'flex', justifyContent:'space-between', gap:'12px', font:'400 12px/1 ' + MF, color:'var(--muted)'}}, h('span', {style:{display:'flex', alignItems:'center', gap:'8px'}}, h('span', {style:{width:'7px', height:'7px', borderRadius:'50%', background:paused ? 'var(--soon)' : 'var(--accent)', boxShadow:paused ? 'none' : '0 0 8px var(--accent)', animation:paused ? 'none' : 'jv-blink 1.4s infinite'}}), paused ? 'em pausa até voltar a abrir o portátil' : 'a trabalhar agora'), h('span', {style:{color:'var(--dim)'}}, 'agentes de exemplo')),
      h('ul', {style:{margin:0, padding:0, listStyle:'none', display:'flex', flexDirection:'column', gap:'10px'}},
        ...CREW.map((c, i) => h('li', {key:c.n + where + closed, style:{display:'flex', alignItems:'center', gap:'14px', border:'1px solid ' + (paused ? 'var(--line)' : 'var(--line-strong)'), borderRadius:'6px', padding:'14px 16px', background:'var(--bg)', opacity:paused ? .6 : 1, transition:'opacity .35s', animation:'jv-drop .4s ' + (i * 0.06) + 's both'}},
          h('span', {'aria-hidden':'true', style:{width:'34px', height:'34px', flex:'none', borderRadius:'50%', background:paused ? 'rgba(226,240,233,.12)' : 'radial-gradient(circle at 35% 30%,#D4FFEC,#5BF0B4 35%,#22D98F 70%,#0A8656)', display:'grid', placeItems:'center', font:'600 13px/1 Geist', color:paused ? 'var(--muted)' : '#03261A'}}, c.n[0]),
          h('span', {style:{flex:1, minWidth:0, display:'flex', flexDirection:'column', gap:'5px'}}, h('span', {style:{font:'500 15px/1.2 Geist'}}, c.n + ' · ' + c.r), h('span', {style:{font:'400 12px/1.3 ' + MF, color:'var(--muted)', whiteSpace:'nowrap', overflow:'hidden', textOverflow:'ellipsis'}}, paused ? 'em pausa' : c.job)),
          paused ? h('span', {style:{font:'400 11px/1 ' + MF, color:'var(--soon)'}}, 'pausa') : h('span', {'aria-hidden':'true', style:{display:'flex', gap:'3px', alignItems:'center', height:'16px'}}, ...[0, 1, 2].map(k => h('span', {key:k, style:{width:'3px', height:'100%', background:'var(--accent)', borderRadius:'2px', transformOrigin:'center', animation:'jv-wave ' + (0.8 + k * 0.15) + 's ' + (-k * 0.12) + 's ease-in-out infinite'}})))))),
      h('p', {style:{margin:'auto 0 0', font:'500 18px/1.35 Geist', letterSpacing:'-0.015em'}}, paused ? 'No seu computador, os agentes param quando ele pára. ' : 'Os agentes continuam a trabalhar. ', h('span', {style:{color:'var(--muted)'}}, paused ? 'Na nuvem, continuariam.' : 'Amanhã de manhã, o relatório está à sua espera.'))));
}

/* ---------- Orb ---------- */
function Orb() {
  const ref = useR();
  useE(() => {
    const c = ref.current, ctx = c.getContext('2d'), dpr = Math.min(2, window.devicePixelRatio || 1);
    const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
    const N = 1100, pts = [];
    for (let k = 0; k < N; k++) { const y = 1 - (k / (N - 1)) * 2, r = Math.sqrt(1 - y * y), th = k * 2.39996; pts.push([Math.cos(th) * r, y, Math.sin(th) * r]); }
    let raf = 0, vis = false, t = 0;
    const size = () => { const b = c.getBoundingClientRect(); c.width = b.width * dpr; c.height = b.height * dpr; };
    size(); window.addEventListener('resize', size);
    const draw = () => {
      const w = c.width, hh = c.height, R = Math.min(w, hh) * 0.42, ca = Math.cos(t), sa = Math.sin(t), ct = Math.cos(0.4), st = Math.sin(0.4);
      ctx.clearRect(0, 0, w, hh);
      for (const p of pts) {
        const x = p[0] * ca - p[2] * sa, z = p[0] * sa + p[2] * ca, y2 = p[1] * ct - z * st, z2 = p[1] * st + z * ct, d = (z2 + 1) / 2;
        const wave = 0.5 + 0.5 * Math.sin(p[1] * 8 + t * 4);
        ctx.fillStyle = 'rgba(34,217,143,' + (0.04 + 0.7 * d * d * (0.45 + 0.55 * wave)).toFixed(3) + ')';
        ctx.beginPath(); ctx.arc(w / 2 + x * R, hh / 2 + y2 * R, (0.5 + 1.6 * d) * dpr, 0, 6.2832); ctx.fill();
      }
    };
    const loop = () => { raf = 0; if (!vis) return; t += 0.004; draw(); if (!reduce) raf = requestAnimationFrame(loop); };
    const io = new IntersectionObserver(e => { vis = e[0].isIntersecting; if (vis && !raf) loop(); });
    io.observe(c); draw();
    return () => { cancelAnimationFrame(raf); io.disconnect(); window.removeEventListener('resize', size); };
  }, []);
  return h('canvas', {ref:ref, 'aria-hidden':'true', style:{position:'absolute', left:'50%', top:'50%', width:'min(820px,110vw)', aspectRatio:'1', transform:'translate(-50%,-50%)', pointerEvents:'none', opacity:.55}});
}

/* ---------- Start ---------- */
const WIDGETS = {heroStage:HeroStage, marquee:Marquee, routines:Routines, timeline:TimelineDemo, routerBlock:RouterBlock, installer:Installer, runWhere:RunWhere, orb:Orb};
document.querySelectorAll('[data-w]').forEach(el => { const C = WIDGETS[el.dataset.w]; if (C) ReactDOM.createRoot(el).render(h(C)); });

/* Tabs written in the page: buttons with data-tab show the picture with the same data-pane. */
document.querySelectorAll('[data-tabs]').forEach(list => {
  const panes = document.querySelectorAll('[data-panes="' + list.dataset.tabs + '"] [data-pane]');
  const tabs = Array.from(list.querySelectorAll('[role="tab"]'));
  const show = (tab) => {
    tabs.forEach(t => { t.setAttribute('aria-selected', t === tab ? 'true' : 'false'); t.tabIndex = t === tab ? 0 : -1; });
    panes.forEach(p => { if (p.dataset.pane === tab.dataset.tab) p.setAttribute('data-on', ''); else p.removeAttribute('data-on'); });
  };
  tabs.forEach((t, k) => {
    t.tabIndex = k ? -1 : 0;
    t.addEventListener('click', () => show(t));
    t.addEventListener('keydown', e => {
      const d = e.key === 'ArrowDown' || e.key === 'ArrowRight' ? 1 : e.key === 'ArrowUp' || e.key === 'ArrowLeft' ? -1 : 0;
      if (!d) return;
      e.preventDefault();
      const n = tabs[(k + d + tabs.length) % tabs.length];
      show(n); n.focus();
    });
  });
});

/* The menu on small screens. */
const menuBtn = document.querySelector('.jv-menu-btn'), menu = document.getElementById('jv-mobile');
if (menuBtn && menu) {
  const set = (open) => { menu.hidden = !open; menuBtn.setAttribute('aria-expanded', open ? 'true' : 'false'); };
  menuBtn.addEventListener('click', () => set(menu.hidden));
  menu.addEventListener('click', e => { if (e.target.closest('a')) set(false); });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && !menu.hidden) { set(false); menuBtn.focus(); } });
  matchMedia('(min-width:981px)').addEventListener('change', e => { if (e.matches) set(false); });
}

/* The header link of the section on screen. */
const navLinks = Array.from(document.querySelectorAll('.jv-navlinks a'));
if ('IntersectionObserver' in window && navLinks.length) {
  const byId = {};
  navLinks.forEach(a => { byId[a.getAttribute('href').slice(1)] = a; });
  const spy = new IntersectionObserver(es => es.forEach(e => {
    if (!e.isIntersecting) return;
    navLinks.forEach(a => a.removeAttribute('aria-current'));
    const a = byId[e.target.id];
    if (a) a.setAttribute('aria-current', 'true');
  }), {rootMargin:'-45% 0px -50% 0px'});
  document.querySelectorAll('main section[id]').forEach(s => spy.observe(s));
}

/* Sections fade in as they are reached. Without this script, or with reduced motion, everything is simply visible. */
const reveals = () => document.querySelectorAll('[data-reveal]');
const showAll = () => reveals().forEach(el => el.setAttribute('data-in', ''));
if (!matchMedia('(prefers-reduced-motion: reduce)').matches && 'IntersectionObserver' in window && document.visibilityState === 'visible') {
  const vh = window.innerHeight;
  reveals().forEach(el => { if (el.getBoundingClientRect().top < vh * 0.95) el.setAttribute('data-in', ''); });
  document.documentElement.classList.add('jv-r');
  requestAnimationFrame(() => document.querySelectorAll('[data-reveal][data-in]').forEach(el => { el.removeAttribute('data-in'); requestAnimationFrame(() => el.setAttribute('data-in', '')); }));
  const io = new IntersectionObserver(es => es.forEach(e => { if (e.isIntersecting) { e.target.setAttribute('data-in', ''); io.unobserve(e.target); } }), {threshold:.12, rootMargin:'0px 0px -6% 0px'});
  reveals().forEach(el => { if (!el.hasAttribute('data-in')) io.observe(el); });
  setTimeout(() => reveals().forEach(el => { if (!el.hasAttribute('data-in') && el.getBoundingClientRect().top < window.innerHeight) el.setAttribute('data-in', ''); }), 2500);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState !== 'visible') showAll(); });
  window.addEventListener('beforeprint', showAll);
}

})();
