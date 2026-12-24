<script setup>
import { ref, reactive, computed, watch, onMounted, nextTick } from 'vue'
import { supabase } from './utils/supabase'

const STORAGE_KEY = 'ta-perto-v6';

function offsetDate(days){
  const d = new Date(); d.setDate(d.getDate()+days);
  const p = n => String(n).padStart(2,'0');
  return d.getFullYear()+'-'+p(d.getMonth()+1)+'-'+p(d.getDate());
}
function nowTime(){
  const d = new Date(), p = n => String(n).padStart(2,'0');
  return p(d.getHours())+':'+p(d.getMinutes());
}
function splitDate(iso){
  const parts = iso.split('-').map(Number);
  return new Date(parts[0], parts[1]-1, parts[2]);
}
function mkVisit(o){
  const total = Math.round(o.base * (1 - (o.discountPct||0)/100) * 100) / 100;
  const v = Object.assign({
    id: 'v'+Math.random().toString(36).slice(2,9),
    client:'Mariana', elder:'Dona Helena', elderAge:74, bairro:'Jardim América', distKm:1.4,
    local:'', obs:'', couponCode:'', status:'aguardando',
    checkinAt:'', concludedAt:'', report:'', rating:0, pin:'', timeline:[], expenses:[],
    checklist:{chegou:true, acompanhou:true, retornou:true}
  }, o, {
    total: total,
    fee: Math.round(total*0.25*100)/100,
    payout: Math.round(total*0.75*100)/100
  });
  if(!v.pin){
    let h=0; const s=String(v.id||'visit');
    for(let i=0;i<s.length;i++) h=(h+s.charCodeAt(i)*7)%9000;
    v.pin=String(1000+h);
  }
  if(!Array.isArray(v.timeline)) v.timeline=[];
  if((v.status==='concluida' || v.status==='em_andamento') && !v.checkinGeo){
    v.checkinGeo = simCoordsFor(v);
    if(v.status==='concluida' && !v.checkoutGeo) v.checkoutGeo = Object.assign({}, v.checkinGeo);
  }
  return v;
}
function seedPhotoFor(id){ const m={camila:'https://i.pravatar.cc/160?img=47',julia:'https://i.pravatar.cc/160?img=44',rafael:'https://i.pravatar.cc/160?img=12',luana:'https://i.pravatar.cc/160?img=32'}; return m[id]||''; }
function simCoordsFor(v){
  // Dourados/MS (-22.2211, -54.8060) + deslocamento determinístico pela distância/local
  let h=0; const s=String((v&&v.id||'')+(v&&v.local||''));
  for(let i=0;i<s.length;i++) h=(h*31 + s.charCodeAt(i)) >>> 0;
  const distKm = Number(v && v.distKm) || 1.5;
  const ang = (h % 360) * Math.PI/180;
  const lat = -22.2211 + (distKm/111) * Math.cos(ang);
  const lng = -54.8060 + (distKm/96) * Math.sin(ang);
  return { lat: Math.round(lat*100000)/100000, lng: Math.round(lng*100000)/100000, accuracyM: 18 + (h % 60), real:false };
}

function seed(){
  const pals = [
    { id:'camila', name:'Camila Souza', age:24, bairro:'Jardim América', distKm:1.4, color:'bg-teal-600', photo:'https://i.pravatar.cc/160?img=47',
      bio:'Estudante de Psicologia · ótima com tecnologia e celular · adora conversar e jogar dominó.',
      rating:4.9, ratingCount:47, status:'aprovado', favorite:true, checks:{rg:true, antecedentes:true, entrevista:true} },
    { id:'julia', name:'Júlia Mendes', age:21, bairro:'Vila Rosa', distKm:2.6, color:'bg-rose-500', photo:'https://i.pravatar.cc/160?img=44',
      bio:'Estudante de Serviço Social · paciente, organizada e boa companhia em consultas.',
      rating:4.8, ratingCount:31, status:'aprovado', checks:{rg:true, antecedentes:true, entrevista:true} },
    { id:'rafael', name:'Rafael Lima', age:32, bairro:'Centro', distKm:3.1, color:'bg-indigo-600', photo:'https://i.pravatar.cc/160?img=12',
      bio:'Motorista e acompanhante experiente · pontual, calmo e conhece todas as clínicas da cidade.',
      rating:4.9, ratingCount:58, status:'aprovado', checks:{rg:true, antecedentes:true, entrevista:true} },
    { id:'luana', name:'Luana Ferreira', age:26, bairro:'Parque dos Ipês', distKm:4.0, color:'bg-sky-600', photo:'https://i.pravatar.cc/160?img=32',
      bio:'Profissional de atendimento ao público · boa com tecnologia e passeios no parque.',
      rating:5.0, ratingCount:0, status:'pendente', checks:{rg:true, antecedentes:true, entrevista:false} },
  ];
  pals.forEach(function(p){ p.checks = Object.assign({rg:false,antecedentes:false,entrevista:false,blocked:false,online:true}, p.checks||{}); });;
  const visits = [
    mkVisit({ id:'v1', serviceId:'consulta', base:140, palId:'camila', status:'aguardando',
      date:offsetDate(1), time:'09:00', local:'Clínica Dourados Odontologia', bairro:'Jardim América', distKm:1.4,
      obs:'Consulta na Dourados Odontologia, não pode pegar sol.' }),
    mkVisit({ id:'v2', serviceId:'visita', base:100, palId:'camila', status:'confirmada',
      date:offsetDate(2), time:'14:00', local:'Casa — Jardim América', bairro:'Jardim América', distKm:1.4,
      obs:'Ajudar a configurar o WhatsApp e fazer companhia para o café da tarde.' }),
    mkVisit({ id:'v3', serviceId:'consulta', base:140, discountPct:20, couponCode:'ODONTO20', palId:'camila', status:'concluida',
      date:offsetDate(-1), time:'09:30', local:'Clínica Dourados Odontologia', bairro:'Jardim América', distKm:1.4,
      obs:'Levar documento e carteirinha do plano.',
      checkinAt:'09:32', concludedAt:'12:28', rating:5,
      timeline:[
        { time:'09:32', text:'Cheguei na casa da Dona Helena', photo:'' },
        { time:'09:50', text:'Chegamos na Clínica Dourados Odontologia', photo:'' },
        { time:'11:20', text:'Consulta finalizada, aguardando a receita', photo:'' },
        { time:'12:28', text:'Deixei a Dona Helena em casa, em segurança', photo:'' },
      ],
      expenses:[{ id:'e1', desc:'Farmácia — medicamentos (comprovante na visita)', amount:48.9, photo:'', status:'aprovada', time:'11:40' }],
      report:'Consulta concluída sem atrasos. A Dra. entregou a receita, passamos na farmácia e já deixei a Dona Helena em casa, com um café passado e tudo organizado.' }),
    mkVisit({ id:'v4', serviceId:'visita', base:100, palId:'camila', status:'concluida',
      date:offsetDate(-4), time:'15:00', local:'Mercado e farmácia — Centro', bairro:'Jardim América', distKm:2.2,
      checkinAt:'15:02', concludedAt:'17:05', rating:5,
      timeline:[
        { time:'15:02', text:'Cheguei na casa da Dona Helena', photo:'' },
        { time:'15:25', text:'Chegamos no mercado, compras com calma', photo:'' },
        { time:'17:05', text:'Deixei ela em casa, em segurança', photo:'' },
      ],
      expenses:[{ id:'e2', desc:'Compras do mercado', amount:132.4, photo:'', status:'pendente', time:'16:10' }],
      report:'Fizemos as compras do mês com calma, ela escolheu cada item. Passamos na farmácia, conferi a listinha e voltei com ela para casa.' }),
    mkVisit({ id:'v5', serviceId:'visita', base:100, palId:'camila', status:'concluida',
      date:offsetDate(-7), time:'10:00', local:'Parque dos Ipês', bairro:'Jardim América', distKm:2.8,
      checkinAt:'10:00', concludedAt:'12:03', rating:5,
      report:'Manhã no Parque dos Ipês, caminhada leve na sombra e um suco no quiosque. Ela adorou rever as amigas do grupo de ginástica.' }),
    mkVisit({ id:'v6', serviceId:'visita', base:100, palId:'julia', status:'concluida',
      client:'Carlos', elder:'Sr. Antônio', elderAge:78, bairro:'Vila Rosa', distKm:2.6,
      date:offsetDate(-2), time:'08:30', local:'Casa — Vila Rosa',
      checkinAt:'08:31', concludedAt:'10:29', rating:5,
      report:'Acompanhei o Sr. Antônio na feira e no mercado. Casa organizada, almoço encaminhado e tudo separado para o almoço.' }),
    mkVisit({ id:'v7', serviceId:'consulta', base:140, palId:'rafael', status:'concluida',
      client:'Fernanda', elder:'Dona Rosa', elderAge:81, bairro:'Centro', distKm:1.1,
      date:offsetDate(-3), time:'13:00', local:'Hospital Cassems',
      checkinAt:'12:58', concludedAt:'16:05', rating:5,
      report:'Exame realizado no Hospital Cassems sem espera longa. Retornei com a Dona Rosa, deixei o laudo guardado e avisei a filha por mensagem.' }),
  ];
  const partners = [
    { id:'p1', name:'Dourados Odontologia', bairro:'Centro', icon:'🦷', coupon:'ODONTO20', pct:20, indications:18 },
    { id:'p2', name:'Clínica Visão Total', bairro:'Jardim América', icon:'👁️', coupon:'VISAO15', pct:15, indications:11 },
    { id:'p3', name:'LabSaúde Dourados', bairro:'Vila Progresso', icon:'🧪', coupon:'LAB10', pct:10, indications:9 },
  ];
  const elders = [
    { elder:'Dona Helena', age:74, bairro:'Jardim América',
      mobilidade:'Anda bem, prefere trajetos com sombra e ritmo tranquilo',
      rotina:'Café da manhã às 8h · jornal da manhã · novela das 21h · dorme cedo',
      preferencias:'Adora conversar, jogar dominó e um café passado na hora. Não gosta de pressa nem de atrasos.',
      cuidados:'Não pode pegar sol forte — levar sombrinha e boné. Levar documento e carteirinha em consultas.',
      casa:'Chave reserva com a vizinha Dona Cida (portão lateral). Caixinha de remédio na gaveta da cozinha — só separar; quem toma é ela.',
      contatos:[
        { label:'Mariana (filha)', phone:'(67) 99999-1234', href:'+5567999991234' },
        { label:'Clínica Dourados Odontologia', phone:'(67) 3422-0000', href:'+556734220000' },
        { label:'Farmácia Central', phone:'(67) 3421-0000', href:'+556734210000' },
      ] },
    { elder:'Sr. Antônio', age:78, bairro:'Vila Rosa',
      mobilidade:'Usa bengala em passeios longos',
      rotina:'Acorda cedo · caminhada na quadra · almoço às 11h30',
      preferencias:'Gosta de feira livre, rádio sertanejo e conversar sobre futebol.',
      cuidados:'Evitar subidas íngremes · levar garrafa de água.',
      casa:'Portão fica só encostado durante o dia · lista de compras na geladeira.',
      contatos:[ { label:'Carlos (filho)', phone:'(67) 98888-4321', href:'+5567988884321' } ] },
    { elder:'Dona Rosa', age:81, bairro:'Centro',
      mobilidade:'Passo curto · prefere cadeira de rodas em hospitais grandes',
      rotina:'Remédio da manhã com o café · descanso após o almoço',
      preferencias:'Aprecia silêncio no carro e histórias da família.',
      cuidados:'Levar a carteirinha do plano e a lista de medicamentos atualizada.',
      casa:'Interfone toca 2x antes de atender · vizinha Sra. Marta tem a chave.',
      contatos:[ { label:'Fernanda (filha)', phone:'(67) 97777-8765', href:'+5567977778765' } ] },
  ];
  const familyMembers = [
    { id:'fm1', name:'Mariana Souza', relation:'Filha', role:'principal', status:'ativo', color:'bg-warm-500', contact:'(67) 99999-1234',
      perms:{ relatorios:true, despesas:true, perfil:true, aprovar:true } },
    { id:'fm2', name:'Ricardo Souza', relation:'Filho', role:'secundario', status:'ativo', color:'bg-indigo-600', contact:'(67) 98888-4321',
      perms:{ relatorios:true, despesas:false, perfil:true, aprovar:false } },
    { id:'fm3', name:'Paula Souza', relation:'Filha', role:'secundario', status:'ativo', color:'bg-rose-500', contact:'(67) 97777-8765',
      perms:{ relatorios:true, despesas:true, perfil:true, aprovar:true } },
  ];
  return { pals: pals, visits: visits, partners: partners, elders: elders, familyMembers: familyMembers };
}

function loadPersisted(){
  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if(!raw) return null;
    const data = JSON.parse(raw);
    if(!data || !Array.isArray(data.visits) || !Array.isArray(data.pals) || !Array.isArray(data.partners)) return null;
    if(!Array.isArray(data.elders)) data.elders = seed().elders;
    if(!Array.isArray(data.familyMembers)) data.familyMembers = seed().familyMembers;
    return data;
  } catch(e){ return null; }
}

    const initial = loadPersisted() || seed();
    const pals = reactive(initial.pals);
    const visits = reactive(initial.visits);
    visits.splice(0, visits.length, ...dedupeVisits(visits));
    const partners = reactive(initial.partners);
    const elders = reactive(initial.elders && initial.elders.length ? initial.elders : seed().elders);
    const familyMembers = reactive(initial.familyMembers && initial.familyMembers.length ? initial.familyMembers : seed().familyMembers);

    const uiPref = reactive({ view:'familiar', collapsed:{ em_andamento:false, aguardando:true, confirmada:true, concluida:true } });
    try { const raw = localStorage.getItem('ta-perto-ui'); if(raw){ const d = JSON.parse(raw); if(d.view) uiPref.view = d.view; if(d.collapsed) Object.assign(uiPref.collapsed, d.collapsed); } } catch(e){}
    const user = ref(null);
    const showLogin = ref(false);
    const loginForm = reactive({ email:'', password:'' });
    const loginError = ref('');
    const notifPanel = ref(false);
    const notifications = reactive([]);
    const NOTIF_KEY = 'ta-perto-notif';
    try { const raw = localStorage.getItem(NOTIF_KEY); if(raw) notifications.splice(0, notifications.length, ...JSON.parse(raw)); } catch(e){}
    function persistNotif(){ try { localStorage.setItem(NOTIF_KEY, JSON.stringify(notifications.slice(0, 60))); } catch(e){} }
    function pushNotif(title, body){
      const role = uiPref.view === 'admin' ? 'admin' : (uiPref.view === 'pal' ? 'pal' : 'familia');
      notifications.unshift({ id:'n'+Date.now()+Math.floor(Math.random()*999), role, title, body, time: nowTime(), read:false });
      persistNotif();
    }
    const unreadCount = computed(()=> notifications.filter(function(n){ return !n.read; }).length);
    function markAllRead(){ notifications.forEach(function(n){ n.read = true; }); persistNotif(); }
    async function supabaseLogin(){
      loginError.value = '';
      const email = loginForm.email.trim(), pw = loginForm.password;
      if(!email || !pw){ loginError.value = 'Informe e-mail e senha.'; return; }
      try {
        const { data, error } = await supabase.auth.signInWithPassword({ email, password: pw });
        if(error) throw error;
        user.value = data.user;
        showLogin.value = false; loginForm.password = '';
        showToast('Bem-vindo(a), ' + email + '! 🔐');
      } catch(e){ loginError.value = 'Não foi possível entrar: ' + (e.message || 'verifique e-mail/senha'); }
    }
    async function supabaseLogout(){ try { await supabase.auth.signOut(); } catch(e){} user.value = null; showToast('Sessão encerrada.'); }
    async function restoreSession(){
      try { const { data } = await supabase.auth.getSession(); user.value = data.session ? data.session.user : null; } catch(e){}
    }
    const views = [
      { id:'familiar', icon:'👨‍👩‍👧', label:'Painel do Familiar' },
      { id:'pal', icon:'🤝', label:'Painel do Acompanhante' },
      { id:'admin', icon:'⚙️', label:'Painel Admin' },
      { id:'facil', icon:'👵', label:'Acesso Fácil' },
    ];
    const view = ref(uiPref.view || 'familiar');
    const mobileNavOpen = ref(false);
    const showPalForm = ref(false);
    const showElderForm = ref(false);
    const elderFormSource = ref('admin');
    const palForm = reactive({ name:'', age:'', bairro:'', distKm:'', color:'bg-teal-600', photo:'', bio:'', phone:'', email:'', status:'pendente', checks:{ rg:false, antecedentes:false, entrevista:false } });
    const elderForm = reactive({ elder:'', age:'', bairro:'', mobilidade:'', rotina:'', preferencias:'', cuidados:'', casa:'', contactsText:'', photo:'' });
    const loadingData = ref(true);
    const currentViewLabel = computed(()=>{ const v = views.find(x=>x.id===view.value); return v ? (v.icon+' '+v.label) : 'Menu'; });
    function selectView(id){ view.value = id; mobileNavOpen.value = false; saveUiPref(); }
    const plans = reactive([
      { id:'avulso', name:'Avulso', desc:'Para quando precisar, sem compromisso mensal.', priceVisita:100, priceConsulta:140, visits:0, unit:'por visita', tag:'sem mensalidade' },
      { id:'essencial', name:'Plano Mensal Essencial', desc:'4 visitas de 2h no mês, mesmo Pal reservado no dia/horário fixo.', priceVisita:90, priceConsulta:110, visits:4, unit:'/ mês', tag:'mais escolhido' },
      { id:'familia', name:'Família', desc:'6 visitas/mês (consulte também por 3h) + até 3 familiares acompanhando relatórios.', priceVisita:79, priceConsulta:99, visits:6, unit:'/ mês', tag:'para irmãos acompanharem' },
    ]);
    const services = [
      { id:'visita', icon:'☕', name:'Visita Avulsa', desc:'Companhia, mercado, farmácia ou ajuda com o celular.', price:100, unit:'/ visita', duration:'2 horas' },
      { id:'consulta', icon:'🏥', name:'Acomp. Consulta / Exame', desc:'Busca em casa, acompanha na clínica e retorna.', price:140, unit:'/ visita', duration:'3 horas' },
      { id:'plano', icon:'📅', name:'Plano Mensal Essencial', desc:'4 visitas de 2h no mês, dias combinados com a família.', price:360, unit:'/ mês', duration:'4 × 2 horas' },
    ];
    const checklistItems = [
      { key:'chegou', label:'Chegou no horário combinado' },
      { key:'acompanhou', label:'Acompanhou na consulta / atividade' },
      { key:'retornou', label:'Retornou para casa em segurança' },
    ];
    const statusSteps = [
      { id:'s1', idx:0 }, { id:'s2', idx:1 }, { id:'s3', idx:2 }, { id:'s4', idx:3 },
    ];

    const currentPalId = ref('camila');
    const toast = reactive({ show:false, msg:'' });
    let toastTimer = null;
    function showToast(msg){
      toast.msg = msg; toast.show = true;
      clearTimeout(toastTimer);
      toastTimer = setTimeout(function(){ toast.show=false; }, 4500);
    }

    const moneyFmt = new Intl.NumberFormat('pt-BR',{ style:'currency', currency:'BRL' });
    const money = v => moneyFmt.format(Number(v)||0);
    const initials = name => (name||'?').split(' ').map(w=>w[0]).slice(0,2).join('').toUpperCase();
    const firstName = name => (name||'').split(' ')[0];
    const palById = id => pals.find(p=>p.id===id) || pals[0];
    const palName = id => palById(id).name;
    const serviceById = id => services.find(s=>s.id===id) || services[0];
    const serviceName = id => serviceById(id).name;
    const serviceDuration = id => serviceById(id).duration;
    const stars = n => '★'.repeat(n) + '☆'.repeat(5-n);

    function fmtDateOnly(v){
      const d = splitDate(v.date);
      return d.toLocaleDateString('pt-BR',{ weekday:'short', day:'2-digit', month:'short' }).replace(/\.$/,'');
    }
    function fmtWhen(v){
      const d = splitDate(v.date);
      const s = d.toLocaleDateString('pt-BR',{ weekday:'long', day:'2-digit', month:'long' });
      return s.charAt(0).toUpperCase()+s.slice(1) + ' · ' + v.time;
    }
    function statusIndex(st){
      return { aguardando:0, confirmada:1, em_andamento:2, concluida:3 }[st] ?? 0;
    }
    function statusPill(st){
      return {
        aguardando:  { label:'Aguardando aceite', cls:'bg-amber-100 text-amber-800' },
        confirmada:  { label:'Confirmada', cls:'bg-brand-50 text-brand-800 ring-1 ring-brand-100' },
        em_andamento:{ label:'📍 Acompanhante no local', cls:'bg-brand-700 text-white' },
        concluida:   { label:'✓ Concluída', cls:'bg-slate-800 text-white' },
        cancelada:   { label:'Cancelada', cls:'bg-red-50 text-red-600 ring-1 ring-red-100' },
        recusada:    { label:'Recusada', cls:'bg-slate-100 text-slate-500 ring-1 ring-slate-200' },
      }[st] || { label: String(st||'—'), cls:'bg-slate-100 text-slate-600' };
    }
    function checkItems(p){
      return [
        { label:'RG / CPF verificado', done: !!p.checks.rg },
        { label:'Antecedentes criminais (PF + estadual)', done: !!p.checks.antecedentes },
        { label:'Entrevista em vídeo realizada', done: !!p.checks.entrevista },
      ];
    }

    const approvedPals = computed(()=> pals.filter(p=>p.status==='aprovado' && !(p.checks && p.checks.blocked)));
    const currentPal = computed(()=> palById(currentPalId.value));
    const familiarVisits = computed(()=> visits.filter(v=>v.client==='Mariana'));
    const nextFamiliar = computed(()=>{
      const upcoming = familiarVisits.value
        .filter(v=>['em_andamento','confirmada','aguardando'].includes(v.status))
        .sort((a,b)=> (a.date+a.time).localeCompare(b.date+b.time));
      return upcoming[0] || null;
    });
    const palRadar = computed(()=> (currentPal.value.checks && currentPal.value.checks.online===false) ? [] : visits.filter(v=>v.palId===currentPalId.value && v.status==='aguardando'));
    const palAgenda = computed(()=> visits.filter(v=>v.palId===currentPalId.value && ['confirmada','em_andamento'].includes(v.status)));
    const palDone = computed(()=> visits.filter(v=>v.palId===currentPalId.value && v.status==='concluida'));
    const palPendingExpenses = computed(()=> visits.flatMap(function(v){ return (Array.isArray(v.expenses)?v.expenses:[]).map(function(e){ return { v:v, e:e }; }); }).filter(function(x){ return x.v.palId===currentPalId.value && x.e.status==='pendente'; }));
    const palWallet = computed(()=>{ const st = palStats.value; return {
      saldoVisitas: st.saldo,
      reembAprovado: st.reembAprov,
      totalReceber: st.saldo + st.reembAprov,
      pendenteAprovacao: st.reembPend,
    }; });

    const palStats = computed(()=>{
      const done = palDone.value;
      const exps = done.flatMap(v => (Array.isArray(v.expenses) ? v.expenses : []));
      return {
        concluidas: done.length,
        saldo: done.reduce((s,v)=>s+v.payout,0),
        reembAprov: exps.filter(e=>e.status==='aprovada').reduce((s,e)=>s+Number(e.amount||0),0),
        reembPend: exps.filter(e=>e.status==='pendente').reduce((s,e)=>s+Number(e.amount||0),0),
      };
    });
    const admin = computed(()=>{
      const done = visits.filter(v=>v.status==='concluida');
      const gmv = done.reduce((s,v)=>s+v.total,0);
      return {
        gmv: gmv,
        fee: Math.round(gmv*0.25*100)/100,
        payout: Math.round(gmv*0.75*100)/100,
        total: visits.length,
        concluidas: done.length,
        andamento: visits.filter(v=>v.status==='em_andamento').length,
        aguardando: visits.filter(v=>v.status==='aguardando').length,
      };
    });

    const reemb = computed(()=>{
      const all = visits.flatMap(v => (Array.isArray(v.expenses) ? v.expenses : []));
      const sum = st => all.filter(e=>e.status===st).reduce((s,e)=>s+Number(e.amount||0),0);
      return { aprovadas: sum('aprovada'), pendentes: sum('pendente'), rejeitadas: sum('rejeitada') };
    });
    const orderedApprovedPals = computed(()=> approvedPals.value.slice().sort((a,b)=> ((b.favorite?1:0)-(a.favorite?1:0))));
    const easyVisit = computed(()=> nextFamiliar.value);
    const easyPal = computed(()=> easyVisit.value ? palById(easyVisit.value.palId) : currentPal.value);

    const booking = reactive({ serviceId:'consulta', date:offsetDate(1), time:'09:00', local:'Clínica Dourados Odontologia', obs:'', palId:'camila' });
    const couponInput = ref('');
    const coupon = reactive({ applied:null, msg:'', error:false });
    const bookingError = ref('');
    let lastBookingKey = '';
    let lastBookingTime = 0;
    const selectedService = computed(()=> serviceById(booking.serviceId));
    const bookingServicePrice = computed(()=> booking.serviceId==='plano' ? (planMonthlyTotal(planById('essencial')) || selectedService.value.price) : selectedService.value.price);
    const bookingCalc = computed(()=>{
      const base = bookingServicePrice.value;
      const pct = coupon.applied ? coupon.applied.pct : 0;
      const discount = Math.round(base*pct)/100;
      return { base: base, discount: discount, total: Math.round((base-discount)*100)/100 };
    });
    function applyCoupon(){
      const code = couponInput.value.trim().toUpperCase();
      coupon.msg=''; coupon.error=false; coupon.applied=null;
      if(!code) return;
      const partner = partners.find(p=>p.coupon===code);
      if(!partner){
        coupon.error = true;
        coupon.msg = 'Cupom "' + code + '" não reconhecido. Tente ODONTO20, VISAO15 ou LAB10.';
        return;
      }
      coupon.applied = { code: partner.coupon, pct: partner.pct, partnerId: partner.id };
      coupon.msg = '✓ ' + partner.name + ': ' + partner.pct + '% de desconto aplicado!';
    }
    function clearCoupon(){ couponInput.value=''; coupon.applied=null; coupon.msg=''; coupon.error=false; }

    function submitBooking(){
      bookingError.value = '';
      if(!booking.date || !booking.time || !booking.local.trim()){ bookingError.value='Preencha data, horário e local.'; return; }
      if(!booking.palId){ bookingError.value='Escolha um acompanhante verificado.'; return; }
      const when = new Date(booking.date+'T'+booking.time);
      if(isNaN(when.getTime()) || when.getTime() <= Date.now()){ bookingError.value='Escolha uma data e horário futuros para a visita.'; return; }
      const bookingKey = [booking.serviceId, booking.date, booking.time, booking.local.trim(), booking.palId].join('|');
      const nowMs = Date.now();
      const alreadyThere = visits.some(v=>v.client==='Mariana' && ['aguardando','confirmada'].indexOf(v.status)>=0 && [v.serviceId, v.date, v.time, v.local, v.palId].join('|')===bookingKey);
      if(bookingKey===lastBookingKey && nowMs-lastBookingTime<5000){ bookingError.value='Esse agendamento acabou de ser criado — evite enviar duas vezes.'; return; }
      if(alreadyThere){ bookingError.value='Já existe uma visita igual agendada (mesmo serviço, data, horário, local e acompanhante).'; return; }
      lastBookingKey = bookingKey; lastBookingTime = nowMs;
      const pal = palById(booking.palId);
      const svc = selectedService.value;
      const v = mkVisit({
        serviceId: booking.serviceId, base: svc.price,
        discountPct: coupon.applied ? coupon.applied.pct : 0,
        couponCode: coupon.applied ? coupon.applied.code : '',
        palId: booking.palId, status:'aguardando',
        date: booking.date, time: booking.time, local: booking.local.trim(),
        obs: booking.obs.trim(), bairro: pal.bairro, distKm: pal.distKm,
      });
      visits.unshift(v);
      persistVisit(v);
      if(coupon.applied){
        const partner = partners.find(p=>p.id===coupon.applied.partnerId);
        if(partner){ partner.indications += 1; persistPartner(partner); }
      }
      clearCoupon(); couponInput.value='';
      pushNotif('Nova visita agendada', serviceName(v.serviceId)+' — '+fmtWhen(v)+' para '+palName(v.palId)+'.');
      showToast('Visita agendada para ' + palName(v.palId) + ' em ' + fmtWhen(v) + '. Ela já está no radar do painel do Acompanhante.');
      collapsedCats[v.status] = false;
      if(supabaseConnected.value) persistVisit(v);
      nextTick(function(){ const el=document.getElementById('visit-'+v.id); if(el) el.scrollIntoView({behavior:'smooth', block:'center'}); });
    }

    function acceptVisit(v){
      v.status = 'confirmada';
      persistVisit(v);
      pushNotif('Visita aceita', palName(v.palId)+' aceitou a visita de '+fmtWhen(v)+'.');
      showToast('Visita aceita! Ela entrou na sua agenda. Faça check-in ao chegar no local.');
    }
    function captureGeo(v){
      return new Promise(function(resolve){
        if(!('geolocation' in navigator)){ resolve(simCoordsFor(v)); return; }
        let done=false;
        const fallback=function(){ if(!done){ done=true; resolve(simCoordsFor(v)); } };
        try {
          navigator.geolocation.getCurrentPosition(function(pos){
            if(done) return; done=true;
            resolve({ lat: Math.round(pos.coords.latitude*100000)/100000, lng: Math.round(pos.coords.longitude*100000)/100000, accuracyM: Math.round(pos.coords.accuracy||30), real:true });
          }, fallback, { timeout:2500, maximumAge:60000 });
        } catch(e){ fallback(); }
        setTimeout(fallback, 3000);
      });
    }
    async function checkIn(v){
      const geo = await captureGeo(v);
      v.checkinGeo = geo;
      v.checkinTs = Date.now();
      v.status = 'em_andamento';
      v.checkinAt = nowTime();
      v.timeline = [{ time: v.checkinAt, text: 'Check-in realizado — acompanhante no local (📍 localização validada)', photo:'' }];
      v.checklist = { chegou:false, acompanhou:false, retornou:false };
      persistVisit(v);
      pushNotif('Check-in realizado', palName(v.palId)+' iniciou a visita às '+v.checkinAt+'.');
      showToast('Check-in feito às ' + v.checkinAt + (geo.real ? ' com GPS real registrado' : ' (localização simulada neste ambiente)') + '. A família já vê que você está com ' + v.elder + '.');
    }
    const allChecked = v => checklistItems.every(i=> v.checklist && v.checklist[i.key]);

    const showConclude = ref(false);
    const concludeVisit = ref(null);
    const reportText = ref('');
    function openConclude(v){ concludeVisit.value = v; reportText.value=''; showConclude.value = true; }
    async function confirmConclude(){
      const v = visits.find(function(x){ return concludeVisit.value && x.id===concludeVisit.value.id; }) || concludeVisit.value;
      if(!v || !reportText.value.trim()) return;
      const geo = await captureGeo(v);
      v.checkoutGeo = geo;
      v.concludedTs = Date.now();
      v.report = reportText.value.trim();
      v.status = 'concluida';
      v.concludedAt = nowTime();
      showConclude.value = false;
      if(v.recurrence && v.recurrence.freq==='semanal' && !v.recurrence.plano){
        const nv = mkVisit({ serviceId:v.serviceId, base:v.base, palId:v.palId, status:'aguardando', date:addDaysISO(v.date,7), time:v.time, local:v.local, bairro:v.bairro, distKm:v.distKm, obs:v.obs, recurrence:Object.assign({}, v.recurrence) });
        visits.unshift(nv);
        persistVisit(nv);
      }
      persistVisit(v);
      pushNotif('Relatório disponível', 'A visita de '+fmtWhen(v)+' foi concluída — leia o relatório.');
      showToast('Visita concluída! Relatório enviado à família e ' + money(v.payout) + ' somados ao seu saldo a receber.');
    }

    const showReport = ref(false);
    const reportVisit = ref(null);
    const viewerIsFamily = computed(()=> view.value==='familiar');
    function openReport(v){ reportVisit.value = v; showReport.value = true; }
    const ratingDraft = reactive({});
    function submitRating(v, n){
      ratingDraft[v.id] = n;
      const pal = palById(v.palId);
      const sum = pal.rating * pal.ratingCount + n;
      pal.ratingCount += 1;
      pal.rating = Math.round((sum / pal.ratingCount) * 10) / 10;
      v.rating = n;
      persistVisit(v);
      persistCompanion(pal);
      showToast('Obrigado! Você avaliou ' + firstName(pal.name) + ' com ' + n + ' estrela(s).' + (n===5 ? ' Que vínculo! Favorite ' + firstName(pal.name) + ' para as próximas visitas no card abaixo.' : ''));
    }

    function pinOf(v){
      if(!v) return '----';
      if(v.pin) return v.pin;
      let h=0; const s=String(v.id||'visit');
      for(let i=0;i<s.length;i++) h=(h+s.charCodeAt(i)*7)%9000;
      return String(1000+h);
    }
    const timelineOf = v => (v && Array.isArray(v.timeline)) ? v.timeline : [];
    const quickUpdates = ['Cheguei no local','A caminho, está tudo bem','Chegamos na clínica','Aguardando atendimento','Consulta / atividade finalizada','Deixei em casa, em segurança'];
    const timelineDraft = reactive({});
    const timelinePhoto = reactive({});
    function onPhoto(ev, v){
      const file = ev.target.files && ev.target.files[0];
      if(!file) return;
      const reader = new FileReader();
      reader.onload = function(){
        const img = new Image();
        img.onload = function(){
          const scale = Math.min(1, 420/Math.max(img.width||420, img.height||420));
          const canvas = document.createElement('canvas');
          canvas.width = Math.max(1, Math.round(img.width*scale));
          canvas.height = Math.max(1, Math.round(img.height*scale));
          canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height);
          timelinePhoto[v.id] = canvas.toDataURL('image/jpeg', 0.72);
        };
        img.src = reader.result;
      };
      reader.readAsDataURL(file);
      ev.target.value = '';
    }
    function sendUpdate(v, text){
      const t = (text||'').trim();
      if(!t && !timelinePhoto[v.id]) return;
      if(!Array.isArray(v.timeline)) v.timeline = [];
      v.timeline.push({ time: nowTime(), text: t || 'Foto enviada da visita', photo: timelinePhoto[v.id] || '' });
      timelinePhoto[v.id] = '';
      timelineDraft[v.id] = '';
      showToast('Atualização enviada — a família já vê na linha do tempo da visita.');
    }
    function sendCustom(v){ sendUpdate(v, timelineDraft[v.id] || ''); }
    function toggleFavorite(p){
      p.favorite = !p.favorite;
      persistCompanion(p);
      showToast(p.favorite
        ? '♥ ' + firstName(p.name) + ' agora é o favorito da família — aparece primeiro nos próximos agendamentos.'
        : firstName(p.name) + ' removido dos favoritos.');
    }
    function rebook(v){
      booking.serviceId = v.serviceId;
      booking.palId = v.palId;
      booking.local = v.local;
      if(v.obs) booking.obs = v.obs;
      view.value = 'familiar';
      window.scrollTo({ top:0, behavior:'smooth' });
      showToast('Agendamento pré-preenchido com ' + firstName(palById(v.palId).name) + '. Confira data e horário e confirme.');
    }
    function partnerStats(p){
      const loaded = visits.filter(v => v.couponCode === p.coupon);
      const done = loaded.filter(v => v.status === 'concluida');
      return {
        usos: loaded.length,
        concluidas: done.length,
        faltasEvitadas: done.length,
        gmv: loaded.reduce((s,v)=>s+v.total,0),
        economia: loaded.reduce((s,v)=>s+(v.base-v.total),0),
      };
    }
    const showPartnerReport = ref(false);
    const reportPartner = ref(null);
    const partnerSummary = computed(()=>{
      const p = reportPartner.value;
      if(!p) return '';
      const s = partnerStats(p);
      const lines = [
        'Relatório Tá Perto — ' + p.name,
        'Cupom parceiro: ' + p.coupon + ' (' + p.pct + '% de desconto)',
        'Link da clínica: apoiosenior.app/parceiro/' + p.coupon,
        '',
        'Indicações registradas: ' + p.indications,
        'Usos do cupom nas visitas: ' + s.usos,
        'Pacientes que compareceram (faltas evitadas): ' + s.faltasEvitadas,
        'Volume originado: ' + money(s.gmv),
        'Economia gerada aos pacientes: ' + money(s.economia),
        '',
        'Obrigado pela parceria! Cada paciente acompanhado chega no horário e não falta.',
      ];
      const pc = periodCoupon(p);
      lines.push('', 'No período '+(period.value==='semanal' ? 'semanal (7 dias)' : 'mensal (30 dias)')+': '+pc.usos+' uso(s) do cupom, '+pc.concluidas+' paciente(s) presente(s), '+money(pc.economia)+' de economia gerada.');
      return lines.join(String.fromCharCode(10));
    });
    function openPartnerReport(pt){ reportPartner.value = pt; showPartnerReport.value = true; }
    async function copyPartnerReport(){
      const ok = await copyText(partnerSummary.value);
      showToast(ok ? 'Resumo da clínica copiado — cole no WhatsApp/e-mail da parceira.' : 'Não consegui copiar automaticamente — selecione o texto do relatório e copie manualmente.');
    }

    const expensesOf = v => (v && Array.isArray(v.expenses)) ? v.expenses : [];
    function expenseSum(v, status){ return expensesOf(v).filter(e=>e.status===status).reduce((s,e)=>s+Number(e.amount||0),0); }
    const expenseDraft = reactive({});
    const expensePhoto = reactive({});
    function ed(v){ if(!expenseDraft[v.id]) expenseDraft[v.id] = { desc:'', amount:'' }; return expenseDraft[v.id]; }
    function onExpensePhoto(ev, v){
      const file = ev.target.files && ev.target.files[0];
      if(!file) return;
      const reader = new FileReader();
      reader.onload = function(){
        const img = new Image();
        img.onload = function(){
          const scale = Math.min(1, 420/Math.max(img.width||420, img.height||420));
          const canvas = document.createElement('canvas');
          canvas.width = Math.max(1, Math.round(img.width*scale));
          canvas.height = Math.max(1, Math.round(img.height*scale));
          canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height);
          expensePhoto[v.id] = canvas.toDataURL('image/jpeg', 0.72);
        };
        img.src = reader.result;
      };
      reader.readAsDataURL(file);
      ev.target.value = '';
    }
    function addExpense(v){
      const d = ed(v);
      let a = String(d.amount||'').trim();
      if(a.indexOf(',') >= 0) a = a.replace(/\./g,'').replace(',','.');
      const amount = Math.round(parseFloat(a)*100)/100;
      if(!d.desc.trim() || !(amount > 0)){ showToast('Informe a descrição e um valor válido (ex.: Farmácia, 48,90).'); return; }
      if(!Array.isArray(v.expenses)) v.expenses = [];
      v.expenses.push({ id:'e'+Date.now(), desc:d.desc.trim(), amount:amount, photo:expensePhoto[v.id]||'', status:'pendente', time:nowTime() });
      persistVisit(v);
      d.desc=''; d.amount=''; expensePhoto[v.id]='';
      showToast('Despesa de ' + money(amount) + ' enviada — a família aprova e o valor volta para você como reembolso.');
    }
    function removeExpense(v, e){
      const i = expensesOf(v).indexOf(e);
      if(i >= 0) v.expenses.splice(i,1);
      persistVisit(v);
    }
    function approveExpense(v, e){
      e.status = 'aprovada';
      persistVisit(v);
      showToast(money(e.amount) + ' aprovado! O reembolso de "' + e.desc + '" entra para o acompanhante (sem taxa da plataforma).');
    }
    function rejectExpense(v, e){
      e.status = 'rejeitada';
      persistVisit(v);
      showToast('Despesa marcada como não reconhecida. O acompanhante vê o motivo no painel dele.');
    }

    function parseContacts(text){
      return String(text||'').split('\n').map(function(l){ return l.trim(); }).filter(Boolean).map(function(l){
        const parts = l.split('|').map(function(x){ return x.trim(); });
        const label = parts[0] || 'Contato';
        const val = parts[1] || '';
        const digits = val.replace(/\D/g,'');
        const href = digits ? (digits.startsWith('55') ? digits : '55'+digits) : '';
        return { label:label, phone: val || '—', href: href };
      }).filter(function(c){ return c.href; });
    }
    function elderProfileOf(name){ return elders.find(e=>e.elder===name) || null; }
    const helenaProfile = computed(()=> elders.find(e=>e.elder==='Dona Helena') || null);
    const editingProfile = ref(false);
    function saveProfile(){
      editingProfile.value = false;
      if(helenaProfile.value) persistElder(helenaProfile.value);
      showToast('Perfil da Dona Helena atualizado — o acompanhante da próxima visita já enxerga as mudanças.');
    }

    const nowTick = ref(Date.now());
    setInterval(function(){ nowTick.value = Date.now(); }, 15000);
    function parseHM(s){ const p=String(s||'').split(':').map(Number); return (p[0]||0)*60+(p[1]||0); }
    function durationOf(v){
      if(!v) return 0;
      if(v.checkinTs && v.concludedTs) return Math.max(0, Math.round((v.concludedTs-v.checkinTs)/60000));
      if(v.checkinTs && v.status==='em_andamento') return Math.max(0, Math.round((nowTick.value-v.checkinTs)/60000));
      if(v.checkinAt && v.concludedAt){ let d=parseHM(v.concludedAt)-parseHM(v.checkinAt); if(d<0) d+=1440; return d; }
      if(v.checkinAt && v.status==='em_andamento'){ let d=parseHM(nowTime())-parseHM(v.checkinAt); if(d<0) d+=1440; return d; }
      return 0;
    }
    function fmtDuration(min){
      min = Math.max(0, Math.round(min||0));
      const h = Math.floor(min/60), m = min%60;
      return h>0 ? (h+'h'+String(m).padStart(2,'0')+'min') : (m+'min');
    }
    function fmtCoord(n){ return Number(n).toFixed(5).replace('.',','); }
    function geoLabel(v){
      const g = v && v.checkinGeo;
      if(!g) return '';
      return fmtCoord(g.lat)+', '+fmtCoord(g.lng)+' (±'+Math.round(g.accuracyM||50)+' m · '+(g.real?'GPS real':'simulado')+')';
    }

    const WEEKDAYS = ['domingo','segunda-feira','terça-feira','quarta-feira','quinta-feira','sexta-feira','sábado'];
    function weekdayOf(iso){ try { return splitDate(iso).getDay(); } catch(e){ return 0; } }
    function weekdayLabel(idx){ return WEEKDAYS[idx] || '—'; }
    function addDaysISO(iso, n){
      const d = splitDate(iso); d.setDate(d.getDate()+n);
      const p = x => String(x).padStart(2,'0');
      return d.getFullYear()+'-'+p(d.getMonth()+1)+'-'+p(d.getDate());
    }
    function nextWeekdayISO(wd){
      const today = offsetDate(0);
      let diff = (wd - splitDate(today).getDay() + 7) % 7;
      if(diff===0) diff = 7;
      return addDaysISO(today, diff);
    }
    function hasUpcomingRecurrence(v){
      if(!v) return false;
      const wd = weekdayOf(v.date);
      return visits.some(function(o){
        return o.id!==v.id && o.palId===v.palId && o.recurrence && o.recurrence.weekdayIdx===wd && ['aguardando','confirmada','em_andamento'].indexOf(o.status)>=0;
      });
    }
    function createRecurrence(v, mode){
      const pal = palById(v.palId);
      const wd = weekdayOf(v.date);
      const date = nextWeekdayISO(wd);
      const seriesId = (v.recurrence && v.recurrence.seriesId) ? v.recurrence.seriesId : ('s'+Date.now());
      const rec = { freq:'semanal', weekdayIdx:wd, seriesId:seriesId, plano: mode==='plano' };
      let nv;
      if(mode==='plano'){
        const pl = planById('essencial');
        const nVis = pl && pl.visits ? pl.visits : 4;
        const unit = pl ? pl.priceVisita : 90;
        for(let i=0;i<nVis;i++){
          const installment = mkVisit({ serviceId:'visita', base:unit, palId:v.palId, status:'aguardando', date:addDaysISO(date, 7*i), time:v.time, local:v.local, bairro:v.bairro, distKm:v.distKm,
            obs:pl.name+' — visita '+(i+1)+' de '+nVis+' com ' + firstName(pal.name) + ' ('+weekdayLabel(wd)+' às '+v.time+').', recurrence:{ freq:'semanal', weekdayIdx:wd, seriesId:seriesId, plano:true, parcela:i+1 } });
          visits.unshift(installment);
          persistVisit(installment);
        }
        showToast(pl.name+' criado: '+nVis+' visitas de 2h ('+money(planMonthlyTotal(pl))+pl.unit+') com ' + firstName(pal.name) + ' reservada toda ' + weekdayLabel(wd) + ' às ' + v.time + '. A primeira já está no radar dela.');
      
      } else {
        nv = mkVisit({ serviceId:v.serviceId, base:v.base, palId:v.palId, status:'aguardando', date:date, time:v.time, local:v.local, bairro:v.bairro, distKm:v.distKm, obs:v.obs, recurrence:rec });
        visits.unshift(nv);
        persistVisit(nv);
        showToast('↻ Recorrência criada: toda ' + weekdayLabel(wd) + ' às ' + v.time + ' com ' + firstName(pal.name) + '. A primeira visita da série já está no radar dela.');
      }
    }
    function cancelRecurrence(v){
      const sid = v.recurrence && v.recurrence.seriesId;
      const targets = visits.filter(function(o){ return o.id===v.id || (sid && o.recurrence && o.recurrence.seriesId===sid && ['aguardando','confirmada'].indexOf(o.status)>=0); });
      targets.forEach(function(o){
        const i = visits.findIndex(function(x){ return x.id===o.id; });
        if(i>=0) visits.splice(i,1);
        deleteVisitRow(o.id);
      });
      showToast(targets.length>1 ? 'Recorrência encerrada — as ' + (targets.length-1) + ' visita(s) restantes da série foram canceladas.' : 'Recorrência encerrada. Nenhuma visita futura será gerada nesta série.');
    }

    const PERMS = [
      { key:'relatorios', label:'Relatórios e linha do tempo' },
      { key:'despesas', label:'Despesas e comprovantes' },
      { key:'perfil', label:'Perfil da Dona Helena' },
      { key:'aprovar', label:'Aprovar despesas' },
    ];
    const secondaryActiveCount = computed(()=> familyMembers.filter(m=>m.role!=='principal' && m.status==='ativo').length);
    const inviteDraft = reactive({ name:'', relation:'Filho(a)', contact:'', perms:{ relatorios:true, despesas:true, perfil:true, aprovar:false } });
    const MEMBER_COLORS = ['bg-teal-600','bg-indigo-600','bg-rose-500','bg-sky-600','bg-amber-500'];
    function addInvite(){
      const name = inviteDraft.name.trim();
      if(!name){ showToast('Informe o nome do familiar para convidar.'); return; }
      familyMembers.push({
        id:'fm'+Date.now(), name:name, relation:inviteDraft.relation, contact:inviteDraft.contact.trim() || '—',
        role:'secundario', status:'convite', color: MEMBER_COLORS[familyMembers.length % MEMBER_COLORS.length],
        perms:Object.assign({}, inviteDraft.perms),
      });
      persistMember(familyMembers[familyMembers.length-1]);
      inviteDraft.name=''; inviteDraft.contact='';
      showToast('Convite enviado para ' + name + '. Quando aceitar, passa a acompanhar relatórios e atualizações da Dona Helena.');
    }
    function acceptInvite(m){
      m.status = 'ativo';
      persistMember(m);
      showToast(firstName(m.name) + ' aceitou o convite e já acompanha a Dona Helena — sem precisar te cobrar atualizações.');
    }
    function removeMember(m){
      const i = familyMembers.findIndex(function(x){ return x.id===m.id; });
      if(i>=0) familyMembers.splice(i,1);
      deleteMemberRow(m.id);
      showToast(firstName(m.name) + ' removido(a) do acesso à conta da Dona Helena.');
    }
    const memberPreview = ref(null);
    function previewMember(m){ memberPreview.value = m; }
    const previewLastVisit = computed(()=>{
      const done = visits.filter(v=>v.client==='Mariana' && v.status==='concluida').sort((a,b)=>(b.date+b.time).localeCompare(a.date+a.time));
      return done[0] || null;
    });

    const period = ref('mensal');
    const refDateISO = computed(()=>{
      const done = visits.filter(v=>v.status==='concluida');
      if(!done.length) return offsetDate(0);
      return done.map(v=>v.date).sort()[done.length-1];
    });
    function periodWindow(){
      const days = period.value==='semanal' ? 7 : 30;
      return { start: addDaysISO(refDateISO.value, -(days-1)), end: refDateISO.value };
    }
    function inPeriod(v){ const w = periodWindow(); return v.date>=w.start && v.date<=w.end; }
    function periodCoupon(p){
      const loaded = visits.filter(v=>v.couponCode===p.coupon && inPeriod(v));
      const done = loaded.filter(v=>v.status==='concluida');
      return { usos: loaded.length, concluidas: done.length, economia: loaded.reduce((s,v)=>s+(v.base-v.total),0), gmv: loaded.reduce((s,v)=>s+v.total,0) };
    }
    const periodSummary = computed(()=>{
      const mine = visits.filter(v=>v.client==='Mariana');
      const done = mine.filter(v=>v.status==='concluida' && inPeriod(v)).sort((a,b)=>(b.date+b.time).localeCompare(a.date+a.time));
      const byService = {};
      done.forEach(v=>{ byService[v.serviceId] = (byService[v.serviceId]||0)+1; });
      const maxCount = Math.max(1, ...Object.values(byService));
      const breakdown = Object.keys(byService).map(id=>({ name:serviceName(id), count:byService[id], pct:Math.round(byService[id]/maxCount*100) }));
      const rated = done.filter(v=>v.rating>0);
      const palsUsed = [...new Set(done.map(v=>v.palId))].map(id=>firstName(palName(id)));
      const upcoming = mine.filter(v=>['aguardando','confirmada','em_andamento'].indexOf(v.status)>=0).sort((a,b)=>(a.date+a.time).localeCompare(b.date+b.time)).slice(0,2);
      let moments=0, photos=0, reembAp=0;
      done.forEach(v=>{
        (Array.isArray(v.timeline)?v.timeline:[]).forEach(e=>{ moments++; if(e.photo) photos++; });
        (Array.isArray(v.expenses)?v.expenses:[]).forEach(e=>{ if(e.photo) photos++; if(e.status==='aprovada') reembAp += Number(e.amount||0); });
      });
      return {
        count: done.length,
        total: done.reduce((s,v)=>s+v.total,0),
        reembAp: reembAp,
        avg: rated.length ? Math.round(rated.reduce((s,v)=>s+v.rating,0)/rated.length*10)/10 : 0,
        breakdown: breakdown,
        items: done.map(v=>({ v:v })),
        palsUsed: palsUsed.join(', ') || '—',
        moments: moments, photos: photos, upcoming: upcoming,
      };
    });
    const summaryText = computed(()=>{
      const s = periodSummary.value;
      const label = period.value==='semanal' ? 'Semanal (últimos 7 dias)' : 'Mensal (últimos 30 dias)';
      const lines = [
        'Resumo Tá Perto — Dona Helena ('+label+')',
        'Visitas concluídas: '+s.count+' · Acompanhantes: '+s.palsUsed,
        'Total investido: '+money(s.total)+' · Reembolsos aprovados: '+money(s.reembAp),
        'Avaliação média: '+(s.avg ? s.avg.toFixed(1).replace('.',',')+' estrelas' : '—'),
        'Momentos na linha do tempo: '+s.moments+(s.photos ? ' ('+s.photos+' com foto)' : ''),
        '',
        'Próximas visitas:',
      ];
      s.upcoming.forEach(v=>{ lines.push('- '+fmtWhen(v)+' · '+serviceName(v.serviceId)+' com '+firstName(palName(v.palId))); });
      if(!s.upcoming.length) lines.push('- Nenhuma visita agendada no período seguinte.');
      lines.push('', 'Obrigado pela confiança — seguimos cuidando com presença, segurança e carinho.');
      return lines.join(String.fromCharCode(10));
    });
    async function copySummary(){
      const ok = await copyText(summaryText.value);
      showToast(ok ? 'Resumo copiado — cole no WhatsApp da família. 💚' : 'Não consegui copiar automaticamente — selecione o texto do resumo e copie manualmente.');
    }

    async function copyText(text){
      try{ await navigator.clipboard.writeText(text); return true; }
      catch(e){
        try{
          const ta=document.createElement('textarea'); ta.value=text; ta.style.position='fixed'; ta.style.opacity='0';
          document.body.appendChild(ta); ta.select();
          const ok=document.execCommand('copy');
          document.body.removeChild(ta);
          return ok;
        }catch(e2){ return false; }
      }
    }
    function isPalOnline(p){ return !p || !p.checks || p.checks.online!==false; }
    function toggleAvailability(p){
      if(!p) return;
      if(!p.checks) p.checks={};
      p.checks.online = p.checks.online===false ? true : false;
      persistCompanion(p);
      showToast(p.checks.online ? '🟢 Você está online — recebendo chamados da região.' : '⚪ Você está offline — os chamados ficam pausados.');
    }
    function cancelVisit(v){
      if(!confirm('Cancelar esta visita? O acompanhante é avisado e o valor é estornado.')) return;
      v.status='cancelada';
      persistVisit(v);
      showToast('Visita cancelada. Ela sai da sua agenda e fica registrada no painel Admin.');
    }
    function declineVisit(v){
      if(!confirm('Recusar este chamado? Ele volta para a fila da plataforma.')) return;
      v.status='recusada';
      persistVisit(v);
      showToast('Chamado recusado e devolvido para a fila da plataforma.');
    }
    const adminFilter = ref('todas');
    const adminSearch = ref('');
    const adminFilters = [
      {key:'todas',label:'Todas'},{key:'aguardando',label:'Aguardando'},{key:'confirmada',label:'Confirmadas'},
      {key:'em_andamento',label:'Em andamento'},{key:'concluida',label:'Concluídas'},{key:'cancelada',label:'Canceladas'},{key:'recusada',label:'Recusadas'},
    ];
    const filteredVisits = computed(()=>{
      const q = adminSearch.value.trim().toLowerCase();
      return visits.filter(v=>{
        if(adminFilter.value!=='todas' && v.status!==adminFilter.value) return false;
        if(!q) return true;
        const hay = [v.client, v.elder, palName(v.palId), serviceName(v.serviceId), v.local].join(' ').toLowerCase();
        return hay.includes(q);
      });
    });

    function printSummary(){ window.print(); }

    function dedupeVisits(list){
      const seen = new Map();
      for(const v of list){
        const k = [v.client, v.serviceId, v.date, v.time, v.palId, v.local, v.obs||'', v.status].join('|');
        if(!seen.has(k)) seen.set(k, v);
      }
      return [...seen.values()];
    }

    const collapsedCats = reactive(uiPref.collapsed);
    function toggleCat(key){ collapsedCats[key] = !collapsedCats[key]; saveUiPref(); }
    function saveUiPref(){ try { localStorage.setItem('ta-perto-ui', JSON.stringify({ view: view.value, collapsed: collapsedCats })); } catch(e){} }
    watch(view, function(v){ uiPref.view = v; saveUiPref(); });

    const visitCategories = [
      { key:'em_andamento', icon:'📍', title:'Em andamento agora', hint:'acompanhante está com a Dona Helena neste momento' },
      { key:'aguardando', icon:'⏳', title:'Aguardando aceite', hint:'na fila do acompanhante' },
      { key:'confirmada', icon:'✅', title:'Confirmadas', hint:'próximas visitas garantidas' },
      { key:'concluida', icon:'✔️', title:'Concluídas', hint:'relatórios e avaliações' },
    ];
    function visitsOfCategory(key){
      const list = familiarVisits.value.filter(v=>v.status===key);
      return list.sort((a,b)=> key==='concluida' ? (b.date+b.time).localeCompare(a.date+a.time) : (a.date+a.time).localeCompare(b.date+b.time));
    }

    function toggleBlockPal(p){
      if(!p.checks) p.checks = {};
      p.checks.blocked = !p.checks.blocked;
      persistCompanion(p);
      pushNotif('Acompanhante '+(p.checks.blocked?'bloqueado':'desbloqueado'), p.name+' foi '+(p.checks.blocked?'bloqueada(o)':'desbloqueada(o)')+' na plataforma.');
      showToast(p.checks.blocked ? p.name+' bloqueada(o) — não aparece para as famílias.' : p.name+' desbloqueada(o).');
    }
    const editingPartner = reactive({ id:null, name:'', bairro:'', coupon:'', pct:20 });
    function startEditPartner(pt){ editingPartner.id=pt.id; editingPartner.name=pt.name; editingPartner.bairro=pt.bairro; editingPartner.coupon=pt.coupon; editingPartner.pct=pt.pct; }
    function savePartner(){
      const pt = partners.find(function(x){ return x.id===editingPartner.id; });
      if(!pt) return;
      pt.name = editingPartner.name.trim() || pt.name;
      pt.bairro = editingPartner.bairro.trim() || pt.bairro;
      pt.coupon = (editingPartner.coupon.trim() || pt.coupon).toUpperCase();
      pt.pct = Math.max(0, Math.min(90, Number(editingPartner.pct)||0));
      persistPartner(pt);
      editingPartner.id = null;
      showToast('Parceira atualizada: '+pt.name+' ('+pt.coupon+' −'+pt.pct+'%).');
    }
    function removePartner(pt){
      if(!confirm('Remover a parceira '+pt.name+'? O cupom '+pt.coupon+' deixará de valer.')) return;
      const i = partners.findIndex(function(x){ return x.id===pt.id; });
      if(i>=0) partners.splice(i,1);
      if(supabaseConnected.value){ try { supabase.from('partners').delete().eq('id', pt.id).then(function(){}); } catch(e){} }
      showToast('Parceira removida: '+pt.name+'.');
    }
    const editingPal = reactive({ id:null, name:'', bio:'' });
    function startEditPal(p){ editingPal.id=p.id; editingPal.name=p.name; editingPal.bio=p.bio||''; }
    function savePal(){
      const p = pals.find(function(x){ return x.id===editingPal.id; });
      if(!p) return;
      p.name = editingPal.name.trim() || p.name;
      p.bio = editingPal.bio.trim();
      persistCompanion(p);
      editingPal.id = null;
      showToast('Acompanhante atualizado: '+p.name+'.');
    }

    function palBadgeClass(p){
      if(p.checks && p.checks.blocked) return 'bg-red-600 text-white';
      return p.status==='aprovado' ? 'bg-brand-700 text-white' : 'bg-amber-500 text-white';
    }
    function palBadgeText(p){
      if(p.checks && p.checks.blocked) return '🚫 Bloqueado';
      return p.status==='aprovado' ? '✓ Aprovado' : 'Pendente';
    }

    function openPalForm(){ palForm.name=''; palForm.age=''; palForm.bairro=''; palForm.distKm=''; palForm.color='bg-teal-600'; palForm.photo=''; palForm.bio=''; palForm.phone=''; palForm.email=''; palForm.status='pendente'; palForm.checks={rg:false,antecedentes:false,entrevista:false}; showPalForm.value = true; }
    async function submitPalForm(){
      const name = palForm.name.trim();
      if(!name){ showToast('Informe o nome do acompanhante.'); return; }
      const id = 'pal'+Date.now();
      const checkBase = { rg:!!palForm.checks.rg, antecedentes:!!palForm.checks.antecedentes, entrevista:!!palForm.checks.entrevista, blocked:false, online:true };
      const novo = {
        id:id, name:name, age: Number(palForm.age)||25, bairro: palForm.bairro.trim()||'Dourados', distKm: Number(String(palForm.distKm).replace(',','.'))||2.0,
        color: palForm.color, photo: palForm.photo.trim(), bio: palForm.bio.trim(),
        rating: 5.0, ratingCount: 0, status: palForm.status, favorite:false, checks: checkBase,
        contactPhone: palForm.phone.trim(), contactEmail: palForm.email.trim(),
      };
      pals.unshift(novo);
      await persistCompanion(novo);
      showPalForm.value = false;
      pushNotif('Novo acompanhante cadastrado', name+' entrou como '+novo.status+'.');
      showToast(name+' cadastrada(o) como '+novo.status+' — já aparece '+(novo.status==='aprovado' ? 'para as famílias.' : 'na fila de curadoria.'));
    }

    function openElderForm(source){
      elderFormSource.value = source || 'admin';
      elderForm.elder=''; elderForm.age=''; elderForm.bairro=''; elderForm.mobilidade=''; elderForm.rotina=''; elderForm.preferencias=''; elderForm.cuidados=''; elderForm.casa=''; elderForm.contactsText=''; elderForm.photo='';
      showElderForm.value = true;
    }
    async function submitElderForm(){
      const nome = elderForm.elder.trim();
      if(!nome){ showToast('Informe o nome do idoso.'); return; }
      const novo = {
        elder: nome, age: Number(elderForm.age)||70, bairro: elderForm.bairro.trim()||'Dourados',
        mobilidade: elderForm.mobilidade.trim(), rotina: elderForm.rotina.trim(), preferencias: elderForm.preferencias.trim(),
        cuidados: elderForm.cuidados.trim(), casa: elderForm.casa.trim(),
        contatos: parseContacts(elderForm.contactsText), photo: elderForm.photo || '',
      };
      const idx = elders.findIndex(function(e){ return e.elder===novo.elder; });
      if(idx>=0) elders.splice(idx,1,novo); else elders.unshift(novo);
      await persistElder(novo);
      showElderForm.value = false;
      pushNotif('Novo idoso cadastrado', nome+' foi adicionado(a) à plataforma.');
      showToast(nome+' cadastrada(o) com sucesso. O perfil já está disponível para a família e o acompanhante.');
    }

    function planById(id){ return plans.find(function(x){ return x.id===id; }) || plans[1]; }
    function planMonthlyTotal(plan){ if(!plan || !plan.visits) return 0; return Math.round(plan.visits * plan.priceVisita * 100)/100; }
    function planTag(plan){ return plan && plan.tag ? plan.tag : ''; }
    function mapPlanFromDb(r){ return { id:r.id, name:r.name, description:r.description||'', priceVisita:Number(r.price_visita||0), priceConsulta:Number(r.price_consulta||0), visits:r.visits||0, unit:r.unit||'', tag:r.tag||'' }; }
    function mapPlanToDb(pl){ return { id:pl.id, name:pl.name, description:pl.description||pl.desc||'', price_visita:pl.priceVisita, price_consulta:pl.priceConsulta, visits:pl.visits||0, unit:pl.unit||'', tag:pl.tag||'' }; }
    async function persistPlan(pl){
      if(!supabaseConnected.value || !pl) return;
      try { const { error } = await supabase.from('plans').upsert(mapPlanToDb(pl), { onConflict:'id' }); if(error) console.warn('[sync] plan', error.message); } catch(e){}
    }
    const editingPlan = reactive({ id:null, name:'', desc:'', priceVisita:90, priceConsulta:110, visits:4, unit:'/ mês', tag:'' });
    function startEditPlan(pl){ editingPlan.id=pl.id; editingPlan.name=pl.name; editingPlan.desc=pl.description||pl.desc||''; editingPlan.priceVisita=pl.priceVisita; editingPlan.priceConsulta=pl.priceConsulta; editingPlan.visits=pl.visits||0; editingPlan.unit=pl.unit||''; editingPlan.tag=pl.tag||''; }
    function savePlan(){
      const pl = plans.find(function(x){ return x.id===editingPlan.id; });
      if(!pl) return;
      pl.name = editingPlan.name.trim() || pl.name;
      pl.description = editingPlan.desc.trim(); pl.desc = pl.description;
      pl.priceVisita = Math.max(0, Number(editingPlan.priceVisita)||0);
      pl.priceConsulta = Math.max(0, Number(editingPlan.priceConsulta)||0);
      pl.visits = Math.max(0, Math.floor(Number(editingPlan.visits)||0));
      pl.unit = (editingPlan.unit||'').trim();
      pl.tag = (editingPlan.tag||'').trim();
      persistPlan(pl);
      if(pl.id==='essencial') services[2].price = planMonthlyTotal(pl) || services[2].price;
      editingPlan.id = null;
      showToast('Plano atualizado: '+pl.name+(pl.visits ? ' — '+money(planMonthlyTotal(pl))+pl.unit : ' — por uso')+'.');
    }
    function planOptionsFor(visit){
      const out = [];
      plans.forEach(function(pl){
        if(!pl.visits) return;
        const per = visit && visit.serviceId==='consulta' ? pl.priceConsulta : pl.priceVisita;
        out.push({ plan:pl, per:per, total: Math.round(per*pl.visits*100)/100 });
      });
      return out;
    }

    const PHOTO_BUCKET = 'fotos';
    function onAvatarFile(ev, opts){
      const file = ev.target.files && ev.target.files[0];
      ev.target.value = '';
      if(!file) return;
      if(!/^image\//.test(file.type)){ showToast('Envie um arquivo de imagem (PNG/JPG).'); return; }
      if(file.size > 8*1024*1024){ showToast('Imagem muito grande (máx. 8 MB).'); return; }
      const reader = new FileReader();
      reader.onload = function(){
        const img = new Image();
        img.onload = async function(){
          const scale = Math.min(1, 480/Math.max(img.width||480, img.height||480));
          const canvas = document.createElement('canvas');
          canvas.width = Math.max(1, Math.round(img.width*scale));
          canvas.height = Math.max(1, Math.round(img.height*scale));
          canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height);
          const blob = await new Promise(function(res){ canvas.toBlob(res,'image/jpeg',0.82); });
          if(!blob){ showToast('Não consegui preparar a imagem.'); return; }
          await uploadAvatar(blob, opts);
        };
        img.onerror = function(){ showToast('Não consegui ler essa imagem.'); };
        img.src = reader.result;
      };
      reader.readAsDataURL(file);
    }
    async function uploadAvatar(blob, opts){
      opts = opts || {};
      const kind = opts.kind === 'elder' ? 'idosos' : 'acompanhantes';
      const safe = String(opts.name||'foto').normalize('NFD').replace(/[\u0300-\u036f]/g,'').replace(/[^a-zA-Z0-9]+/g,'-').replace(/^-|-$/g,'').toLowerCase() || 'foto';
      const path = kind + '/' + safe + '-' + Date.now() + '.jpg';
      try {
        const { error } = await supabase.storage.from(PHOTO_BUCKET).upload(path, blob, { contentType:'image/jpeg', upsert:true });
        if(error) throw error;
        const url = supabase.storage.from(PHOTO_BUCKET).getPublicUrl(path).data.publicUrl;
        if(opts.apply) opts.apply(url);
        showToast('Foto enviada para o Storage ✓');
        return url;
      } catch(e){
        console.warn('[storage] upload falhou', e);
        showToast('Upload para o Storage falhou (bucket "fotos" criado? rode supabase/storage.sql). Mantive o preview local quando possível.');
        if(opts.apply) opts.apply('');
        return '';
      }
    }
    async function submitPalPhoto(p){
      // salva a foto atual (URL ou upload ja aplicado) no cadastro do acompanhante
      await persistCompanion(p);
    }

    function approvePal(p){
      p.checks.entrevista = true;
      p.status = 'aprovado';
      persistCompanion(p);
      persistCompanion(p);
      pushNotif('Acompanhante aprovado', p.name+' foi aprovada(o) e já aparece para as famílias.');
      showToast(p.name + ' aprovada(o) e já visível para as famílias no agendamento.');
    }

    watch([visits, pals, partners, elders, familyMembers], ()=>{
      try { localStorage.setItem(STORAGE_KEY, JSON.stringify({ visits: visits, pals: pals, partners: partners, elders: elders, familyMembers: familyMembers })); } catch(e){}
    }, { deep:true });



const supabaseConnected = ref(false)
const supabaseSynced = ref(false)
function replaceArray(arr, items){ arr.splice(0, arr.length, ...items); }
function mapCompanionFromDb(r){ return { id:r.id, name:r.name, age:r.age, bairro:r.bairro, distKm:Number(r.dist_km||0), color:r.color, photo:r.photo||seedPhotoFor(r.id), bio:r.bio, rating:Number(r.rating||0), ratingCount:r.rating_count||0, status:r.status, favorite:!!r.favorite, checks:Object.assign({rg:false,antecedentes:false,entrevista:false,blocked:false,online:true}, r.checks||{}) }; }
function mapCompanionToDb(p){ return { id:p.id, name:p.name, age:p.age, bairro:p.bairro, dist_km:p.distKm, color:p.color, photo:p.photo||null, bio:p.bio, rating:p.rating, rating_count:p.ratingCount, status:p.status, favorite:!!p.favorite, checks:p.checks }; }
function mapPartnerFromDb(r){ return { id:r.id, name:r.name, bairro:r.bairro, icon:r.icon, coupon:r.coupon, pct:r.pct, indications:r.indications||0 }; }
function mapPartnerToDb(p){ return { id:p.id, name:p.name, bairro:p.bairro, icon:p.icon, coupon:p.coupon, pct:p.pct, indications:p.indications||0 }; }
function mapElderFromDb(r){ return { elder:r.elder, age:r.age, bairro:r.bairro, mobilidade:r.mobilidade, rotina:r.rotina, preferencias:r.preferencias, cuidados:r.cuidados, casa:r.casa, contatos:r.contatos||[] }; }
function mapElderToDb(e){ return { elder:e.elder, age:e.age, bairro:e.bairro, mobilidade:e.mobilidade, rotina:e.rotina, preferencias:e.preferencias, cuidados:e.cuidados, casa:e.casa, contatos:e.contatos||[], photo:e.photo||null }; }
function mapMemberFromDb(r){ return { id:r.id, name:r.name, relation:r.relation, role:r.role, status:r.status, color:r.color, contact:r.contact, perms:r.perms||{} }; }
function mapMemberToDb(m){ return { id:m.id, name:m.name, relation:m.relation, role:m.role, status:m.status, color:m.color, contact:m.contact, perms:m.perms||{} }; }
function mapVisitFromDb(r){
  return { id:r.id, client:r.client, elder:r.elder, elderAge:r.elder_age, bairro:r.bairro, distKm:Number(r.dist_km||0), local:r.local, obs:r.obs||'', couponCode:r.coupon_code||'', status:r.status, serviceId:r.service_id, palId:r.pal_id, base:Number(r.base||0), discountPct:Number(r.discount_pct||0), total:Number(r.total||0), fee:Number(r.fee||0), payout:Number(r.payout||0), pin:r.pin||'', date:String(r.visit_date||'').slice(0,10), time:r.visit_time||'09:00', checkinAt:r.checkin_at||'', concludedAt:r.concluded_at||'', checkinTs:r.checkin_ts||null, concludedTs:r.concluded_ts||null, checkinGeo:r.checkin_geo||null, checkoutGeo:r.checkout_geo||null, report:r.report||'', rating:r.rating||0, timeline:r.timeline||[], expenses:r.expenses||[], checklist:r.checklist||{chegou:true,acompanhou:true,retornou:true}, recurrence:r.recurrence||null };
}
function mapVisitToDb(v){
  const pct = v.discountPct ? v.discountPct : (v.base ? Math.max(0, Math.round((1 - v.total/v.base)*100)) : 0);
  return { id:v.id, client:v.client, elder:v.elder, elder_age:v.elderAge, bairro:v.bairro, dist_km:v.distKm, local:v.local, obs:v.obs||'', coupon_code:v.couponCode||'', status:v.status, service_id:v.serviceId, pal_id:v.palId, base:v.base, discount_pct:pct, total:v.total, fee:v.fee, payout:v.payout, pin:v.pin||'', checkin_at:v.checkinAt||'', concluded_at:v.concludedAt||'', checkin_ts:v.checkinTs||null, concluded_ts:v.concludedTs||null, checkin_geo:v.checkinGeo||null, checkout_geo:v.checkoutGeo||null, report:v.report||'', rating:v.rating||0, timeline:v.timeline||[], expenses:v.expenses||[], checklist:v.checklist||{}, recurrence:v.recurrence||null, visit_date:v.date, visit_time:v.time };
}
async function persistVisit(v){ if(!supabaseConnected.value||!v) return; try{ const {error}=await supabase.from('visits').upsert(mapVisitToDb(v),{onConflict:'id'}); if(error) console.warn('[sync] visit', error.message); }catch(e){} }
async function deleteVisitRow(id){ if(!supabaseConnected.value) return; try{ await supabase.from('visits').delete().eq('id',id); }catch(e){} }
async function persistCompanion(p){ if(!supabaseConnected.value||!p) return; try{ const {error}=await supabase.from('companions').upsert(mapCompanionToDb(p),{onConflict:'id'}); if(error) console.warn('[sync] companion', error.message); }catch(e){} }
async function persistPartner(p){ if(!supabaseConnected.value||!p) return; try{ await supabase.from('partners').upsert(mapPartnerToDb(p),{onConflict:'id'}); }catch(e){} }
async function persistElder(e){ if(!supabaseConnected.value||!e) return; try{ await supabase.from('elder_profiles').upsert(mapElderToDb(e),{onConflict:'elder'}); }catch(e){} }
async function persistMember(m){ if(!supabaseConnected.value||!m) return; try{ await supabase.from('family_members').upsert(mapMemberToDb(m),{onConflict:'id'}); }catch(e){} }
async function deleteMemberRow(id){ if(!supabaseConnected.value) return; try{ await supabase.from('family_members').delete().eq('id',id); }catch(e){} }
let sbChannel = null;
let reloadTimer = null;
function scheduleReload(){ clearTimeout(reloadTimer); reloadTimer = setTimeout(function(){ loadFromSupabase(true); }, 600); }
function subscribeRealtime(){
  if(sbChannel) return;
  try {
    sbChannel = supabase.channel('ta-perto-live')
      .on('postgres_changes', { event:'*', schema:'public', table:'visits' }, scheduleReload)
      .on('postgres_changes', { event:'*', schema:'public', table:'companions' }, scheduleReload)
      .on('postgres_changes', { event:'*', schema:'public', table:'partners' }, scheduleReload)
      .subscribe();
  } catch(e){ console.warn('[sync] realtime indisponivel', e); }
}
async function loadFromSupabase(fromRealtime){
  try {
    const results = await Promise.all([
      supabase.from('companions').select('*'),
      supabase.from('partners').select('*'),
      supabase.from('elder_profiles').select('*'),
      supabase.from('plans').select('*').order('sort_order', { ascending:true }),
      supabase.from('family_members').select('*'),
      supabase.from('visits').select('*').order('visit_date', { ascending:false }),
    ]);
    const firstError = results.map(function(r){ return r.error; }).find(Boolean);
    if(firstError){ console.warn('[Ta Perto] Supabase nao respondeu como esperado — modo local ativo.', firstError.message); return; }
    const c = results[0].data, p = results[1].data, e = results[2].data, f = results[3].data, v = results[4].data, plRows = results[5] && results[5].data;
    supabaseConnected.value = true;
    if(!fromRealtime){ const pend = (c||[]).filter(function(x){ return x.status==='pendente'; }); pend.forEach(function(x){ pushNotif('Aguardando aprovação', x.name+' concluiu a etapa de documentos e aguarda revisão.'); }); }
    if(plRows && plRows.length){ replaceArray(plans, plRows.map(mapPlanFromDb)); const ess = plans.find(function(x){ return x.id==='essencial'; }); if(ess) services[2].price = planMonthlyTotal(ess) || services[2].price; }
    else if(!fromRealtime){ for(const plDef of plans) await persistPlan(plDef); }
    if(c && c.length){ replaceArray(pals, c.map(mapCompanionFromDb)); if(!fromRealtime){ for(const cp of pals){ if(cp.photo) persistCompanion(cp); } } }
    if(p && p.length) replaceArray(partners, p.map(mapPartnerFromDb));
    if(e && e.length) replaceArray(elders, e.map(mapElderFromDb));
    else if(!fromRealtime){ for(const ed of elders) await persistElder(ed); }
    if(f && f.length) replaceArray(familyMembers, f.map(mapMemberFromDb));
    else if(!fromRealtime){ for(const m of familyMembers) await persistMember(m); }
    if(v && v.length) replaceArray(visits, dedupeVisits(v.map(mapVisitFromDb)));
    else if(!fromRealtime){ for(const vis of dedupeVisits(visits)) await persistVisit(vis); }
    supabaseSynced.value = true;
    loadingData.value = false;
    subscribeRealtime();
    console.log('[Ta Perto] Supabase conectado e sincronizado ✓');
  } catch(err){ console.warn('[Ta Perto] Supabase indisponivel — modo local (localStorage).', err); loadingData.value = false; }
}
onMounted(function(){ restoreSession(); loadFromSupabase(false); })

</script>

<template>


  <!-- Sidebar (desktop) + header compacto (mobile) -->
  <div class="lg:hidden sticky top-0 z-50 bg-brand-800 text-white shadow-soft">
    <div class="flex items-center gap-3 px-4 py-3">
      <div class="w-10 h-10 rounded-2xl bg-warm-500 flex items-center justify-center text-xl shadow shrink-0" aria-hidden="true">🤝</div>
      <div class="leading-tight min-w-0">
        <p class="font-display font-bold text-lg truncate">Tá Perto</p>
        <p class="text-[11px] text-teal-100/90 -mt-0.5 truncate">Dourados · MS — protótipo demonstrativo</p>
      </div>
      <button @click="notifPanel=!notifPanel" class="relative ml-auto shrink-0 w-10 h-10 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center" aria-label="Notificações">🔔<span v-if="unreadCount" class="absolute -top-1 -right-1 min-w-[20px] h-5 px-1 rounded-full bg-warm-500 text-white text-[11px] font-extrabold flex items-center justify-center">{{ unreadCount }}</span></button>
      <button type="button" class="shrink-0 w-10 h-10 rounded-full bg-white/10 hover:bg-white/20 flex items-center justify-center text-lg" @click="mobileNavOpen=!mobileNavOpen" :aria-expanded="mobileNavOpen" aria-label="Abrir menu de painéis">{{ mobileNavOpen ? '✕' : '☰' }}</button>
    </div>
    <nav v-show="mobileNavOpen" class="px-3 pb-3 flex flex-col gap-1.5" aria-label="Alternar painel (mobile)">
      <button v-for="v in views" :key="v.id" @click="selectView(v.id)"
        :class="['w-full text-left whitespace-nowrap px-4 py-3.5 rounded-2xl text-sm font-bold transition', view===v.id ? 'pill-active shadow' : 'text-teal-50 hover:bg-white/15']">
        {{ v.icon }} {{ v.label }}
      </button>
      <div class="flex flex-wrap items-center gap-2 pt-2 px-1">
        <span v-if="supabaseConnected" class="text-[11px] font-extrabold bg-emerald-400/20 text-emerald-100 px-3 py-2 rounded-full">☁ Supabase ✓</span>
        <button v-if="!user" @click="showLogin=true" class="text-xs font-bold bg-white/10 hover:bg-white/20 px-3.5 py-2.5 rounded-full">🔐 Entrar</button>
        <button v-else @click="supabaseLogout" class="text-xs font-bold bg-white/10 hover:bg-white/20 px-3.5 py-2.5 rounded-full max-w-full truncate">Sair ({{ user.email }})</button>
      </div>
    </nav>
  </div>

  <aside class="hidden lg:flex fixed inset-y-0 left-0 z-50 w-[280px] flex-col bg-brand-800 text-white shadow-lift">
    <div class="flex items-center gap-3 px-5 pt-6 pb-5">
      <div class="w-12 h-12 rounded-2xl bg-warm-500 flex items-center justify-center text-2xl shadow shrink-0" aria-hidden="true">🤝</div>
      <div class="leading-tight min-w-0">
        <p class="font-display font-bold text-xl truncate">Tá Perto</p>
        <p class="text-[11px] text-teal-100/90 -mt-0.5">Dourados · MS — protótipo demonstrativo</p>
      </div>
    </div>
    <nav class="px-4 flex flex-col gap-1.5" aria-label="Alternar painel">
      <button v-for="v in views" :key="v.id" @click="selectView(v.id)"
        :class="['w-full text-left whitespace-nowrap px-4 py-3.5 rounded-2xl text-sm font-bold transition flex items-center gap-2', view===v.id ? 'pill-active shadow' : 'text-teal-50 hover:bg-white/15']">
        <span>{{ v.icon }}</span><span class="truncate">{{ v.label }}</span>
        <span v-if="view===v.id" class="ml-auto text-brand-700">›</span>
      </button>
    </nav>
    <div class="mt-auto px-4 pb-5 space-y-2.5">
      <span v-if="supabaseConnected" class="inline-flex items-center text-[11px] font-extrabold bg-emerald-400/20 text-emerald-100 px-3 py-2 rounded-full">☁ Supabase ✓</span>
      <button @click="notifPanel=!notifPanel" class="relative w-full flex items-center gap-2 text-sm font-bold bg-white/10 hover:bg-white/20 px-4 py-3 rounded-2xl transition">🔔 Notificações<span v-if="unreadCount" class="ml-auto min-w-[22px] h-[22px] px-1.5 rounded-full bg-warm-500 text-white text-[11px] font-extrabold flex items-center justify-center">{{ unreadCount }}</span></button>
      <button v-if="!user" @click="showLogin=true" class="w-full text-left text-sm font-bold bg-white/10 hover:bg-white/20 px-4 py-3 rounded-2xl transition">🔐 Entrar</button>
      <button v-else @click="supabaseLogout" class="w-full text-left text-sm font-bold bg-white/10 hover:bg-white/20 px-4 py-3 rounded-2xl transition truncate">Sair ({{ user.email }})</button>
      <p class="text-[11px] text-teal-100/60 px-1 pt-1">Companhia verificada para quem você ama.</p>
    </div>
  </aside>

  <div v-if="toast.show" class="fixed top-20 left-4 right-4 sm:left-auto sm:right-4 lg:left-auto lg:right-6 z-[70] slide-up sm:max-w-sm">
    <div class="bg-slate-900 text-white rounded-2xl shadow-lift px-5 py-4 flex gap-3 items-start">
      <span class="text-xl">✅</span>
      <div><p class="font-bold text-sm">Pronto!</p><p class="text-sm text-slate-200 mt-0.5">{{ toast.msg }}</p></div>
      <button @click="toast.show=false" class="ml-1 text-slate-400 hover:text-white">✕</button>
    </div>
  </div>

  <div v-if="notifPanel" class="fixed inset-0 z-[60] sm:left-auto sm:right-4 sm:top-20 lg:right-6 sm:bottom-auto sm:w-[380px] bg-slate-900/40 sm:bg-transparent flex" @click.self="notifPanel=false">
    <div class="bg-white sm:rounded-3xl shadow-lift w-full sm:w-[380px] max-h-[92dvh] overflow-y-auto p-5 mt-auto sm:mt-0 rounded-t-[24px] slide-up">
      <div class="flex items-center gap-2.5"><h3 class="font-display text-xl font-bold text-brand-900">🔔 Notificações</h3><span v-if="unreadCount" class="text-[11px] font-extrabold bg-warm-500 text-white px-2 py-1 rounded-full">{{ unreadCount }} nova(s)</span><button @click="markAllRead" class="ml-auto text-xs font-extrabold text-brand-700 underline">Marcar tudo como lido</button><button @click="notifPanel=false" class="w-8 h-8 rounded-full bg-slate-100 font-bold">✕</button></div>
      <div v-if="notifications.length" class="space-y-2.5 mt-4">
        <div v-for="n in notifications" :key="n.id" :class="['rounded-2xl border p-3.5', n.read ? 'border-slate-100 bg-slate-50/70' : 'border-brand-100 bg-brand-50']">
          <p class="text-sm font-extrabold text-brand-900">{{ n.title }} <span class="font-semibold text-slate-400 text-xs">· {{ n.time }}</span></p>
          <p class="text-sm text-slate-600 mt-0.5">{{ n.body }}</p>
        </div>
      </div>
      <p v-else class="text-sm text-slate-400 mt-4 text-center py-8">Nenhuma notificação ainda.<br>Novidades de visitas, check-ins e aprovações aparecem aqui.</p>
    </div>
  </div>

  <div class="lg:pl-[280px] min-w-0"><main class="w-full min-w-0 max-w-[1400px] mx-auto px-3 sm:px-6 lg:px-8 py-5 sm:py-8 pb-20">
    <div v-if="loadingData" class="animate-pulse space-y-4" aria-label="Carregando dados...">
      <div class="h-44 rounded-[28px] bg-slate-200"></div>
      <div class="grid sm:grid-cols-3 gap-4"><div class="h-28 rounded-[24px] bg-slate-200"></div><div class="h-28 rounded-[24px] bg-slate-200"></div><div class="h-28 rounded-[24px] bg-slate-200"></div></div>
      <div class="h-72 rounded-[24px] bg-slate-200"></div>
      <p class="text-center text-sm font-semibold text-slate-400">Carregando suas informações…</p>
    </div>

    <section v-if="view==='familiar'">
      <div class="rounded-[28px] bg-gradient-to-br from-brand-700 via-brand-800 to-brand-900 text-white p-6 sm:p-8 shadow-lift relative overflow-hidden">
        <div class="absolute -right-10 -top-10 w-56 h-56 rounded-full bg-white/10"></div>
        <div class="absolute right-24 top-16 w-24 h-24 rounded-full bg-warm-500/20"></div>
        <div class="relative flex flex-col md:flex-row md:items-center gap-6">
          <div class="flex items-center gap-4">
            <div class="w-16 h-16 shrink-0 rounded-full bg-warm-400 text-brand-900 font-display font-bold text-2xl flex items-center justify-center ring-4 ring-white/25">M</div>
            <div>
              <p class="text-teal-100 text-sm font-semibold">Boa tarde 👋</p>
              <h1 class="font-display text-3xl sm:text-4xl font-bold leading-tight">Olá, Mariana</h1>
              <p class="text-teal-50/90 mt-1">Cuidando de <strong>Dona Helena, 74 anos</strong> — Jardim América, Dourados</p>
            </div>
          </div>
          <div class="md:ml-auto grid grid-cols-3 gap-3 text-center w-full md:w-auto">
            <div class="bg-white/10 backdrop-blur rounded-2xl px-4 py-3"><p class="text-xl sm:text-2xl font-extrabold">{{ familiarVisits.filter(v=>v.status==='concluida').length }}</p><p class="text-[11px] uppercase tracking-wide text-teal-100">Visitas feitas</p></div>
            <div class="bg-white/10 backdrop-blur rounded-2xl px-4 py-3"><p class="text-xl sm:text-2xl font-extrabold">{{ familiarVisits.filter(v=>v.status==='confirmada'||v.status==='em_andamento').length }}</p><p class="text-[11px] uppercase tracking-wide text-teal-100">Confirmadas</p></div>
            <div class="bg-white/10 backdrop-blur rounded-2xl px-4 py-3"><p class="text-xl sm:text-2xl font-extrabold">{{ familiarVisits.filter(v=>v.status==='aguardando').length }}</p><p class="text-[11px] uppercase tracking-wide text-teal-100">Aguardando</p></div>
          </div>
        </div>
        <div v-if="nextFamiliar" class="relative mt-6 bg-white text-slate-800 rounded-2xl p-4 flex flex-col sm:flex-row sm:items-center gap-3 shadow">
          <span class="text-2xl">📅</span>
          <p class="text-sm"><strong>Próximo compromisso:</strong> {{ serviceName(nextFamiliar.serviceId) }} — {{ fmtWhen(nextFamiliar) }}<br class="sm:hidden"> <span class="text-slate-500">com {{ palName(nextFamiliar.palId) }} · {{ nextFamiliar.local }}</span></p>
          <span :class="['sm:ml-auto text-xs font-extrabold px-3 py-1.5 rounded-full whitespace-nowrap', (statusPill(nextFamiliar.status)||{}).cls||'']">{{ (statusPill(nextFamiliar.status)||{}).label||'' }}</span>
        </div>
      </div>

      <div class="mt-4 flex gap-3 items-start bg-amber-50 border border-amber-200 rounded-2xl px-5 py-4">
        <span class="text-xl shrink-0">🛡️</span>
        <p class="text-sm text-amber-900"><strong>Companhia, não enfermagem.</strong> Nossos acompanhantes verificados ajudam com presença, tarefas do dia a dia e tecnologia — mas <strong>não</strong> realizam procedimentos médicos, administração de medicação ou banho. Para necessidades clínicas, conte com um profissional de saúde.</p>
      </div>

      <div class="mt-4 bg-brand-50 border-2 border-brand-100 rounded-2xl px-5 py-4 flex flex-col sm:flex-row sm:items-center gap-3">
        <p class="text-sm text-brand-900"><strong>👵 Modo Acesso Fácil:</strong> tela grande e simples para a Dona Helena — com botão de ligação em 1 clique e o PIN do acompanhante.</p>
        <button @click="view='facil'" class="sm:ml-auto shrink-0 bg-brand-700 hover:bg-brand-800 text-white font-extrabold px-5 py-3.5 rounded-xl shadow">Abrir Acesso Fácil</button>
      </div>

      <div class="mt-4 flex flex-wrap items-center gap-3 bg-white rounded-[24px] shadow-soft border border-slate-100 p-5">
        <div class="min-w-0">
          <p class="font-extrabold text-brand-900">Cadastrar quem será acompanhado</p>
          <p class="text-sm text-slate-500">Adicione um idoso e preencha rotina, preferências e contatos — o acompanhante enxerga só o necessário.</p>
        </div>
        <button @click="openElderForm('familiar')" class="ml-auto shrink-0 bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm px-5 py-3.5 rounded-xl shadow">+ Cadastrar idoso</button>
      </div>

      <div v-if="helenaProfile" class="mt-4 bg-white rounded-[24px] shadow-soft border border-slate-100 p-5 sm:p-6">
        <div class="flex flex-wrap items-start gap-3.5">
          <div class="w-14 h-14 rounded-full bg-warm-100 text-warm-600 font-display font-bold text-2xl flex items-center justify-center shrink-0">DH</div>
          <div class="min-w-[220px] flex-1">
            <h2 class="font-display text-xl font-bold text-brand-900 leading-tight">Perfil da Dona Helena</h2>
            <p class="text-sm text-slate-500">74 anos · Jardim América · {{ helenaProfile.mobilidade }}</p>
            <input v-if="editingProfile" v-model="helenaProfile.mobilidade" class="mt-2 w-full rounded-xl border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none">
          </div>
          <button @click="editingProfile=!editingProfile" class="bg-slate-100 hover:bg-slate-200 font-bold text-sm px-4 py-2.5 rounded-xl">{{ editingProfile ? 'Cancelar edição' : '✏️ Editar perfil' }}</button>
        </div>
        <div class="grid md:grid-cols-2 gap-4 mt-5">
          <div class="bg-slate-50 rounded-2xl p-4 space-y-3.5">
            <div>
              <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">🕗 Rotina</p>
              <p v-if="!editingProfile" class="text-sm text-slate-700 mt-1 leading-relaxed">{{ helenaProfile.rotina }}</p>
              <textarea v-else v-model="helenaProfile.rotina" rows="2" class="mt-1.5 w-full rounded-xl border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none resize-none"></textarea>
            </div>
            <div>
              <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">💚 Preferências e companhia</p>
              <p v-if="!editingProfile" class="text-sm text-slate-700 mt-1 leading-relaxed">{{ helenaProfile.preferencias }}</p>
              <textarea v-else v-model="helenaProfile.preferencias" rows="2" class="mt-1.5 w-full rounded-xl border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none resize-none"></textarea>
            </div>
          </div>
          <div class="space-y-3">
            <div class="bg-amber-50 border border-amber-200 rounded-2xl p-4">
              <p class="text-xs font-extrabold uppercase tracking-wide text-amber-700">⚠️ Cuidados importantes</p>
              <p v-if="!editingProfile" class="text-sm text-amber-900 mt-1 leading-relaxed">{{ helenaProfile.cuidados }}</p>
              <textarea v-else v-model="helenaProfile.cuidados" rows="2" class="mt-1.5 w-full rounded-xl border-2 border-amber-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none resize-none"></textarea>
            </div>
            <div class="bg-brand-50 border border-brand-100 rounded-2xl p-4">
              <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">🏠 Casa — informações práticas</p>
              <p v-if="!editingProfile" class="text-sm text-slate-700 mt-1 leading-relaxed">{{ helenaProfile.casa }}</p>
              <textarea v-else v-model="helenaProfile.casa" rows="2" class="mt-1.5 w-full rounded-xl border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none resize-none"></textarea>
            </div>
          </div>
        </div>
        <div class="flex flex-wrap gap-2 mt-4">
          <a v-for="c in helenaProfile.contatos" :key="c.label" :href="'tel:'+c.href" class="text-sm font-bold bg-white border-2 border-slate-200 hover:border-brand-600 rounded-full px-4 py-2.5 transition">📞 {{ c.label }} · {{ c.phone }}</a>
        </div>
        <div class="flex flex-wrap items-center gap-3 mt-4">
          <p class="text-xs text-slate-400">🔒 Visível só para você e para o acompanhante da visita — a equipe Tá Perto não acessa o conteúdo.</p>
          <button v-if="editingProfile" @click="saveProfile" class="sm:ml-auto bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm px-5 py-3 rounded-xl shadow">Salvar perfil</button>
        </div>
      </div>

      <div class="mt-4 bg-white rounded-[24px] shadow-soft border border-slate-100 p-5 sm:p-6">
        <div class="flex flex-wrap items-start gap-3">
          <div>
            <h2 class="font-display text-xl font-bold text-brand-900">👨‍👩‍👧 Família da Dona Helena</h2>
            <p class="text-sm text-slate-500 mt-1">Irmãos acompanham relatórios, linha do tempo e despesas — sem precisar te cobrar atualização toda visita. Você continua como responsável principal.</p>
          </div>
          <span class="ml-auto text-xs font-extrabold bg-brand-50 text-brand-800 px-3 py-2 rounded-full">{{ familyMembers.length }} membro(s) · {{ secondaryActiveCount }} secundário(s) ativo(s)</span>
        </div>
        <div class="grid md:grid-cols-3 gap-3 mt-5">
          <div v-for="m in familyMembers" :key="m.id" class="rounded-2xl border-2 p-4" :class="m.status==='ativo' ? 'border-slate-100 bg-slate-50/60' : 'border-amber-200 bg-amber-50/60'">
            <div class="flex items-center gap-3">
              <div :class="['w-11 h-11 rounded-full text-white font-extrabold flex items-center justify-center shrink-0', m.color]">{{ initials(m.name) }}</div>
              <div class="min-w-0">
                <p class="font-extrabold leading-tight truncate">{{ m.name }}</p>
                <p class="text-xs text-slate-500">{{ m.relation }} · {{ m.contact }}</p>
              </div>
            </div>
            <div class="flex flex-wrap gap-1.5 mt-3">
              <span :class="['text-[11px] font-extrabold px-2 py-1 rounded-full', m.role==='principal' ? 'bg-brand-700 text-white' : 'bg-slate-200 text-slate-700']">{{ m.role==='principal' ? '★ Responsável principal' : 'Secundário' }}</span>
              <span :class="['text-[11px] font-extrabold px-2 py-1 rounded-full', m.status==='ativo' ? 'bg-brand-50 text-brand-800' : 'bg-amber-500 text-white']">{{ m.status==='ativo' ? '✓ Ativo' : 'Convite enviado' }}</span>
            </div>
            <ul class="mt-3 space-y-1.5 text-[13px]">
              <li v-for="perm in PERMS" :key="perm.key" class="flex items-center gap-2">
                <span :class="['w-5 h-5 rounded-md flex items-center justify-center text-[10px] font-extrabold shrink-0', m.perms[perm.key] ? 'bg-brand-600 text-white' : 'bg-slate-200 text-slate-400']">{{ m.perms[perm.key] ? '✓' : '—' }}</span>
                <span :class="m.perms[perm.key] ? 'text-slate-700 font-semibold' : 'text-slate-400'">{{ perm.label }}</span>
              </li>
            </ul>
            <div class="flex flex-wrap gap-1.5 mt-3.5">
              <button @click="previewMember(m)" class="text-xs font-extrabold bg-white border border-slate-200 hover:border-brand-600 px-3 py-2 rounded-lg">👁 Pré-visualizar acesso</button>
              <button v-if="m.status!=='ativo'" @click="acceptInvite(m)" class="text-xs font-extrabold bg-brand-700 text-white px-3 py-2 rounded-lg">Aceitar convite (demo)</button>
              <button v-if="m.role!=='principal'" @click="removeMember(m)" class="text-xs font-extrabold text-red-600 bg-white border border-red-100 px-3 py-2 rounded-lg">Remover</button>
            </div>
          </div>
        </div>
        <form @submit.prevent="addInvite" class="mt-5 border-2 border-dashed border-slate-200 rounded-2xl p-4 sm:p-5">
          <p class="font-extrabold text-brand-900">Convidar um familiar</p>
          <div class="grid sm:grid-cols-[1fr,170px,1fr] gap-2.5 mt-3">
            <input v-model="inviteDraft.name" required placeholder="Nome (ex.: Ricardo Souza)" class="rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
            <select v-model="inviteDraft.relation" class="rounded-xl border-2 border-slate-200 px-3 py-2.5 text-sm font-bold focus:border-brand-600 focus:outline-none bg-white">
              <option>Filho(a)</option><option>Cônjuge</option><option>Irmão(ã)</option><option>Neto(a)</option><option>Sobrinho(a)</option><option>Outro familiar</option>
            </select>
            <input v-model="inviteDraft.contact" placeholder="WhatsApp ou e-mail (opcional)" class="rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
          </div>
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mt-4 mb-2">O que essa pessoa poderá ver?</p>
          <div class="flex flex-wrap gap-2">
            <label v-for="perm in PERMS" :key="perm.key" class="flex items-center gap-2 bg-slate-50 border border-slate-200 rounded-full px-3.5 py-2.5 cursor-pointer">
              <input type="checkbox" v-model="inviteDraft.perms[perm.key]" class="w-4 h-4 accent-teal-700">
              <span class="text-sm font-semibold">{{ perm.label }}</span>
            </label>
          </div>
          <button type="submit" class="mt-4 bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm px-6 py-3.5 rounded-xl shadow">Enviar convite</button>
          <p class="text-xs text-slate-400 mt-2.5">Na demo, use “Aceitar convite” no card para simular o aceite. A principal (você) sempre aprova despesas quando optar.</p>
        </form>
      </div>

      <div id="resumo-print" class="mt-4 bg-gradient-to-br from-brand-800 to-brand-900 text-white rounded-[24px] shadow-lift p-5 sm:p-6 relative overflow-hidden">
        <div class="absolute -right-8 -top-8 w-44 h-44 rounded-full bg-white/10"></div>
        <div class="relative flex flex-wrap items-start gap-3">
          <div>
            <h2 class="font-display text-2xl font-bold">📊 Resumo da Dona Helena</h2>
            <p class="text-sm text-teal-100 mt-1">{{ period==='semanal' ? 'Últimos 7 dias de visitas concluídas' : 'Últimos 30 dias de visitas concluídas' }} — ideal para compartilhar com a família e renovar o plano.</p>
          </div>
          <div class="ml-auto flex bg-white/15 p-1 rounded-full shrink-0">
            <button @click="period='semanal'" :class="['px-4 py-2 rounded-full text-sm font-extrabold transition', period==='semanal' ? 'bg-white text-brand-900 shadow' : 'text-white hover:bg-white/15']">Semanal</button>
            <button @click="period='mensal'" :class="['px-4 py-2 rounded-full text-sm font-extrabold transition', period==='mensal' ? 'bg-white text-brand-900 shadow' : 'text-white hover:bg-white/15']">Mensal</button>
          </div>
        </div>
        <div class="relative grid grid-cols-2 lg:grid-cols-4 gap-3 mt-5 text-center">
          <div class="bg-white/10 rounded-2xl px-4 py-4"><p class="text-3xl font-extrabold">{{ periodSummary.count }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-teal-100 mt-1">Visitas concluídas</p></div>
          <div class="bg-white/10 rounded-2xl px-4 py-4"><p class="text-2xl font-extrabold pt-1">{{ money(periodSummary.total) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-teal-100 mt-1">Total investido</p></div>
          <div class="bg-white/10 rounded-2xl px-4 py-4"><p class="text-3xl font-extrabold text-warm-400">{{ periodSummary.avg ? periodSummary.avg.toFixed(1).replace('.',',') : '—' }}<span v-if="periodSummary.avg" class="text-xl"> ★</span></p><p class="text-[11px] font-bold uppercase tracking-wide text-teal-100 mt-1">Avaliação média</p></div>
          <div class="bg-white/10 rounded-2xl px-4 py-4"><p class="text-2xl font-extrabold pt-1">{{ money(periodSummary.reembAp) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-teal-100 mt-1">Reembolsos aprovados</p></div>
        </div>
        <div class="relative grid lg:grid-cols-2 gap-5 mt-5">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-teal-100">Por tipo de visita</p>
            <div v-for="b in periodSummary.breakdown" :key="b.name" class="flex items-center gap-3 mt-2.5">
              <span class="w-28 sm:w-44 shrink-0 text-sm font-semibold truncate">{{ b.name }}</span>
              <span class="flex-1 h-3 rounded-full bg-white/15 overflow-hidden"><span class="block h-full bg-warm-400 rounded-full" :style="{ width: b.pct + '%' }"></span></span>
              <span class="font-extrabold w-8 text-right">{{ b.count }}</span>
            </div>
            <p v-if="!periodSummary.breakdown.length" class="text-sm text-teal-100 mt-2">Nenhuma visita concluída neste período.</p>
            <p class="text-sm text-teal-100 mt-4">🕘 <strong class="text-white">{{ periodSummary.moments }} momento(s)</strong> registrados na linha do tempo<span v-if="periodSummary.photos"> · 📷 {{ periodSummary.photos }} com foto</span> · acompanhantes: <strong class="text-white">{{ periodSummary.palsUsed }}</strong></p>
          </div>
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-teal-100">✨ Destaques do período</p>
            <ul class="mt-2 space-y-1.5 text-sm">
              <li v-for="item in periodSummary.items" :key="item.v.id">✓ <strong>{{ fmtDateOnly(item.v) }}</strong> — {{ serviceName(item.v.serviceId) }} com {{ firstName(palName(item.v.palId)) }} <span v-if="item.v.rating" class="text-warm-400">{{ stars(item.v.rating) }}</span></li>
            </ul>
            <p class="text-xs font-extrabold uppercase tracking-wide text-teal-100 mt-4">Próximas visitas</p>
            <p v-for="v in periodSummary.upcoming" :key="v.id" class="text-sm mt-1">📅 {{ fmtWhen(v) }} · {{ serviceName(v.serviceId) }} com {{ firstName(palName(v.palId)) }}</p>
            <p v-if="!periodSummary.upcoming.length" class="text-sm text-teal-100 mt-1">Nenhuma visita agendada — que tal repetir a última? ↻</p>
          </div>
        </div>
        <div class="relative flex flex-wrap gap-2.5 mt-6">
          <button @click="copySummary" class="bg-warm-500 hover:bg-warm-600 text-white font-extrabold text-sm px-6 py-3.5 rounded-xl shadow">📋 Copiar resumo do período</button>
          <button @click="printSummary" class="bg-white/10 hover:bg-white/20 font-extrabold text-sm px-6 py-3.5 rounded-xl">🖨 Imprimir / salvar PDF</button>
        </div>
      </div>

      <div class="mt-6">
        <div class="flex flex-wrap items-baseline gap-2.5 px-1">
          <h2 class="font-display text-2xl font-bold text-brand-900">Planos para sua família</h2>
          <span class="text-xs font-bold text-slate-400 uppercase tracking-wide">sem fidelidade · cancele quando quiser</span>
        </div>
        <div class="grid md:grid-cols-3 gap-4 mt-4">
          <div v-for="pl in plans" :key="pl.id" class="relative bg-white rounded-[24px] border-2 shadow-soft p-6" :class="pl.id==='essencial' ? 'border-brand-600 ring-4 ring-brand-50' : 'border-slate-100'">
            <span v-if="planTag(pl)" class="absolute -top-3 left-5 text-[11px] font-extrabold px-3 py-1.5 rounded-full" :class="pl.id==='essencial' ? 'bg-warm-500 text-white' : 'bg-brand-700 text-white'">{{ planTag(pl) }}</span>
            <p class="font-display text-xl font-bold text-brand-900">{{ pl.name }}</p>
            <p v-if="pl.id==='avulso'" class="mt-3"><span class="text-lg font-extrabold text-brand-800">{{ money(pl.priceVisita) }}</span> <span class="text-sm text-slate-400">/ visita 2h · {{ money(pl.priceConsulta) }} consulta 3h</span></p>
            <p v-else class="mt-3"><span class="text-3xl font-extrabold text-brand-800">{{ money(planMonthlyTotal(pl)) }}</span> <span class="text-sm text-slate-400">{{ pl.unit }}</span></p>
            <p class="text-sm text-slate-500 mt-2 leading-relaxed">{{ pl.desc }}</p>
            <ul class="text-sm text-slate-600 mt-3.5 space-y-1.5">
              <li v-if="pl.id==='avulso'">✓ Pal verificado, PIN e check-in com GPS</li>
              <li v-if="pl.id==='avulso'">✓ Relatório + despesas aprovadas pela família</li>
              <li v-if="pl.visits">✓ {{ pl.visits }} visitas/mês com o mesmo Pal reservado</li>
              <li v-if="pl.visits">✓ Linha do tempo em tempo real e Acesso Fácil/SOS</li>
              <li v-if="pl.id==='familia'">✓ Até 3 familiares vendo relatórios e despesas</li>
              <li v-if="pl.id==='essencial'">✓ Resumo mensal para renovar com tranquilidade</li>
            </ul>
            <p class="text-xs text-slate-400 mt-4">25% plataforma · 75% Pal · despesas reembolsadas à parte, sem taxa.</p>
          </div>
        </div>
      </div>

      <div class="grid lg:grid-cols-12 gap-6 mt-6 items-start">
        <form @submit.prevent="submitBooking" class="lg:col-span-12 bg-white rounded-[24px] shadow-soft border border-slate-100 p-5 sm:p-7">
          <h2 class="font-display text-2xl font-bold text-brand-900">Agendar uma visita</h2>
          <p class="text-sm text-slate-500 mt-1">Em menos de 1 minuto. Você acompanha tudo em tempo real abaixo.</p>

          <p class="font-bold text-sm mt-6 mb-2.5">1 · O que você precisa?</p>
          <div class="grid sm:grid-cols-3 gap-3">
            <label v-for="s in services" :key="s.id" class="cursor-pointer">
              <input type="radio" v-model="booking.serviceId" :value="s.id" class="peer sr-only">
              <div class="h-full rounded-2xl border-2 p-4 transition peer-checked:border-brand-600 peer-checked:bg-brand-50 border-slate-200 hover:border-teal-300">
                <div class="text-2xl">{{ s.icon }}</div>
                <p class="font-extrabold text-[15px] mt-2 leading-snug">{{ s.name }}</p>
                <p class="text-xs text-slate-500 mt-1 leading-relaxed">{{ s.desc }}</p>
                <p class="mt-3"><span class="font-extrabold text-brand-700 text-lg">R$ {{ s.id==='plano' ? planMonthlyTotal(planById('essencial')) : s.price }}</span> <span class="text-xs text-slate-400">{{ s.unit }}</span></p>
                <p class="text-[11px] font-bold text-slate-400 uppercase tracking-wide mt-0.5">{{ s.duration }}</p>
              </div>
            </label>
          </div>

          <p class="font-bold text-sm mt-7 mb-2.5">2 · Quando e onde?</p>
          <div class="grid sm:grid-cols-2 gap-3">
            <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Data</span>
              <input v-model="booking.date" type="date" :min="offsetDate(0)" @keydown.enter.prevent required class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
            <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Horário</span>
              <input v-model="booking.time" type="time" @keydown.enter.prevent required class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
            <label class="block sm:col-span-2"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Local / endereço</span>
              <input v-model="booking.local" list="lugares" @keydown.enter.prevent required placeholder="Ex.: Clínica Dourados Odontologia" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none">
              <datalist id="lugares">
                <option value="Casa — Jardim América"></option><option value="Clínica Dourados Odontologia"></option>
                <option value="Hospital Cassems"></option><option value="Clínica Visão Total"></option>
                <option value="LabSaúde Dourados"></option><option value="Parque dos Ipês"></option>
                <option value="Mercado e farmácia — Centro"></option>
              </datalist></label>
            <label class="block sm:col-span-2"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Observações para o acompanhante <span class="normal-case font-medium">(opcional)</span></span>
              <textarea v-model="booking.obs" rows="2" placeholder="Ex.: Consulta na Dourados Odontologia, não pode pegar sol. Levar óculos e documento." class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none resize-none"></textarea></label>
          </div>

          <p class="font-bold text-sm mt-7 mb-2.5">3 · Cupom de parceiro <span class="font-medium text-slate-400">(opcional)</span></p>
          <div class="flex gap-2">
            <input v-model="couponInput" @keydown.enter.prevent="applyCoupon" placeholder="Ex.: ODONTO20" class="flex-1 min-w-0 uppercase rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none font-semibold tracking-wide">
            <button type="button" @click="applyCoupon" class="bg-brand-700 hover:bg-brand-800 text-white font-bold px-5 rounded-xl">Aplicar</button>
            <button v-if="coupon.applied" type="button" @click="clearCoupon" class="text-slate-400 hover:text-slate-600 px-2 font-bold">✕</button>
          </div>
          <p v-if="coupon.msg" class="text-sm mt-2 font-semibold" :class="coupon.error ? 'text-red-600' : 'text-brand-700'">{{ coupon.msg }}</p>
          <p class="text-xs text-slate-400 mt-1.5">Dica da demo: clínicas parceiras em Dourados — <button type="button" @click="couponInput='ODONTO20';applyCoupon()" class="font-bold text-brand-700 underline">ODONTO20</button>, VISAO15 e LAB10.</p>

          <p class="font-bold text-sm mt-7 mb-2.5">4 · Quem vai acompanhar a Dona Helena?</p>
          <div class="grid gap-3 sm:grid-cols-2 xl:grid-cols-3">
            <label v-for="p in orderedApprovedPals" :key="p.id" class="cursor-pointer">
              <input type="radio" v-model="booking.palId" :value="p.id" class="peer sr-only">
              <div class="h-full rounded-2xl border-2 p-4 transition peer-checked:border-brand-600 peer-checked:bg-brand-50 border-slate-200 hover:border-teal-300">
                <div class="flex items-center gap-3">
                  <div :class="['relative w-12 h-12 shrink-0', p.photo ? '' : 'rounded-full text-white font-extrabold flex items-center justify-center '+p.color]"><img v-if="p.photo" :src="p.photo" :alt="p.name" class="w-12 h-12 rounded-full object-cover ring-2 ring-white" @error="p.photo=''"><span v-else class="w-12 h-12 rounded-full text-white font-extrabold flex items-center justify-center" :class="p.color">{{ initials(p.name) }}</span></div>
                  <div class="min-w-0">
                    <p class="font-extrabold leading-tight truncate">{{ p.name }}, {{ p.age }}</p>
                    <p class="text-xs text-slate-500">📍 {{ p.bairro }} · {{ p.distKm }} km</p>
                  </div>
                </div>
                <div class="flex flex-wrap gap-1.5 mt-3">
                  <span class="text-[11px] font-extrabold bg-brand-700 text-white px-2 py-1 rounded-full">✓ Verificado</span>
                  <span v-if="p.favorite" class="text-[11px] font-extrabold bg-rose-500 text-white px-2 py-1 rounded-full">♥ Favorito da família</span>
                  <span class="text-[11px] font-extrabold bg-amber-100 text-amber-800 px-2 py-1 rounded-full">★ {{ p.rating.toFixed(1).replace('.',',') }} ({{ p.ratingCount }})</span>
                </div>
                <p class="text-xs text-slate-500 mt-2.5 leading-relaxed">{{ p.bio }}</p>
                <button type="button" @click.prevent.stop="toggleFavorite(p)" :class="['mt-3 text-xs font-extrabold px-3 py-2 rounded-full transition', p.favorite ? 'bg-rose-500 text-white' : 'bg-rose-50 text-rose-600 hover:bg-rose-100']">{{ p.favorite ? '♥ Favorito — toque para remover' : '♡ Favoritar para próximas visitas' }}</button>
              </div>
            </label>
          </div>
          <p v-if="!approvedPals.length" class="text-sm text-slate-400">Nenhum acompanhante aprovado no momento.</p>

          <div class="mt-7 bg-slate-50 border border-slate-200 rounded-2xl p-5">
            <div class="flex justify-between text-sm"><span class="text-slate-500">{{ selectedService.name }} · {{ selectedService.duration }}</span><span class="font-bold">{{ money(bookingCalc.base) }}</span></div>
            <div v-if="bookingCalc.discount>0" class="flex justify-between text-sm mt-1.5 text-brand-700"><span>Cupom {{ coupon.applied.code }} (−{{ coupon.applied.pct }}%)</span><span class="font-bold">− {{ money(bookingCalc.discount) }}</span></div>
            <div class="flex justify-between items-baseline mt-3 pt-3 border-t border-slate-200"><span class="font-bold">Total a pagar</span><span class="font-extrabold text-2xl text-brand-800">{{ money(bookingCalc.total) }}</span></div>
            <p class="text-xs text-slate-400 mt-1">Sem taxa de serviço para a família nesta demo. O acompanhante recebe 75% — você apoia quem acompanha. 💚</p>
          </div>
          <p v-if="bookingError" class="text-sm font-semibold text-red-600 mt-3">{{ bookingError }}</p>
          <button type="submit" class="mt-5 w-full bg-warm-500 hover:bg-warm-600 text-white font-extrabold text-lg py-4 rounded-2xl shadow-lift transition active:scale-[.99]">
            Confirmar agendamento · {{ money(bookingCalc.total) }}
          </button>
          <p class="text-center text-xs text-slate-400 mt-3">Ao agendar, o pedido aparece no radar do acompanhante escolhido. Troque para o painel dele no topo para aceitar.</p>
        </form>

        <div class="lg:col-span-12 min-w-0">
          <div class="flex items-baseline justify-between gap-3 px-1">
            <h2 class="font-display text-2xl font-bold text-brand-900">Minhas visitas</h2>
            <span class="text-xs font-bold text-slate-400 uppercase tracking-wide">tempo real</span>
          </div>
          <div class="mt-4 space-y-8">
            <section v-for="cat in visitCategories" :key="cat.key" v-show="visitsOfCategory(cat.key).length">
              <button type="button" @click="toggleCat(cat.key)" :aria-expanded="!collapsedCats[cat.key]" class="w-full flex items-center gap-2.5 px-3.5 py-3 rounded-2xl bg-white border border-slate-100 shadow-soft hover:border-brand-100 transition text-left">
                <span :class="['w-7 h-7 shrink-0 rounded-full bg-brand-50 text-brand-800 flex items-center justify-center text-sm font-extrabold transition-transform duration-200', collapsedCats[cat.key] ? '' : 'rotate-90']">{{ collapsedCats[cat.key] ? '›' : '▾' }}</span>
                <h3 class="font-display text-lg font-bold text-brand-900">{{ cat.icon }} {{ cat.title }}</h3>
                <span class="ml-auto text-[11px] font-extrabold bg-brand-700 text-white px-2.5 py-1 rounded-full">{{ visitsOfCategory(cat.key).length }}</span>
              </button>
              <div v-show="!collapsedCats[cat.key]" class="grid gap-4 mt-3 md:grid-cols-2 xl:grid-cols-3 items-start">
                <article v-for="v in visitsOfCategory(cat.key)" :key="v.id" :id="'visit-'+v.id" class="bg-white rounded-[22px] border border-slate-100 shadow-soft p-5 pop">
              <div class="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <p class="font-extrabold leading-snug">{{ serviceName(v.serviceId) }}</p>
                  <p class="text-sm text-slate-500 mt-0.5">{{ fmtWhen(v) }}</p>
                </div>
                <span :class="['text-[11px] font-extrabold px-2.5 py-1.5 rounded-full whitespace-nowrap text-center', (statusPill(v.status)||{}).cls||'']">{{ (statusPill(v.status)||{}).label||'' }}</span>
              </div>
              <div class="flex items-center gap-1.5 mt-4" aria-hidden="true">
                <template v-for="step in statusSteps" :key="step.id">
                  <div :class="['flex-1 h-2 rounded-full', statusIndex(v.status) >= step.idx ? 'bg-brand-600' : 'bg-slate-200']"></div>
                </template>
              </div>
              <div class="flex items-center gap-3 mt-4">
                <div :class="['relative w-11 h-11 shrink-0', palById(v.palId).photo ? '' : 'rounded-full text-white font-extrabold flex items-center justify-center '+palById(v.palId).color]"><img v-if="palById(v.palId).photo" :src="palById(v.palId).photo" :alt="palName(v.palId)" class="w-11 h-11 rounded-full object-cover ring-2 ring-white" @error="palById(v.palId).photo=''"><span v-else class="w-11 h-11 rounded-full text-white font-extrabold flex items-center justify-center" :class="palById(v.palId).color">{{ initials(palName(v.palId)) }}</span></div>
                <div class="text-sm min-w-0">
                  <p class="font-bold truncate">{{ palName(v.palId) }} <span class="text-brand-700 text-xs font-extrabold">✓ verificado</span></p>
                  <p class="text-slate-500 truncate">📍 {{ v.local }}</p>
                </div>
                <p class="ml-auto font-extrabold text-brand-800 whitespace-nowrap">{{ money(v.total) }}</p>
              </div>
              <p v-if="v.obs" class="text-sm bg-slate-50 rounded-xl px-3.5 py-2.5 mt-3.5 text-slate-600">“{{ v.obs }}”</p>
              <p v-if="v.status==='em_andamento'" class="text-sm font-semibold text-brand-700 mt-3.5">📍 Acompanhante está com a Dona Helena desde {{ v.checkinAt }}. Você receberá o relatório ao concluir.</p>
              <p v-if="v.status==='em_andamento' && v.checkinGeo" class="text-sm text-slate-500 mt-1">Localização do check-in registrada ✓ · permanência atual: <strong class="text-brand-800">{{ fmtDuration(durationOf(v)) }}</strong></p>
              <div v-if="v.status==='confirmada'||v.status==='em_andamento'" class="mt-4 bg-amber-50 border border-amber-200 rounded-2xl p-4">
                <p class="text-sm text-slate-700"><strong>🔐 PIN da visita: <span class="font-mono font-extrabold text-xl tracking-[.25em] text-brand-900">{{ pinOf(v) }}</span></strong><br><span class="text-slate-500">A Dona Helena confirma esse código com o acompanhante antes de abrir a porta.</span></p>
                <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mt-3.5">Durante a visita, ela pode pedir ajuda:</p>
                <div class="grid grid-cols-2 gap-2 mt-2">
                  <a href="tel:+5567999991234" class="text-center bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm py-3.5 rounded-xl">📞 Ligar para Mariana</a>
                  <a href="tel:08005550199" class="text-center bg-slate-800 hover:bg-slate-900 text-white font-extrabold text-sm py-3.5 rounded-xl">🆘 Suporte Tá Perto</a>
                </div>
              </div>
              <div v-if="timelineOf(v).length" class="mt-4">
                <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">🕘 Linha do tempo da visita</p>
                <ol class="mt-2.5 space-y-2 border-l-2 border-brand-100 ml-2 pl-4">
                  <li v-for="(e, i) in timelineOf(v)" :key="i" class="relative text-sm text-slate-700">
                    <span class="absolute -left-[21px] top-1.5 w-2.5 h-2.5 rounded-full bg-brand-600"></span>
                    <span class="font-extrabold text-brand-800">{{ e.time }}</span> — {{ e.text }}
                    <img v-if="e.photo" :src="e.photo" alt="Foto da visita" class="mt-1.5 h-20 w-28 object-cover rounded-xl border border-slate-200">
                  </li>
                </ol>
              </div>
              <div v-if="expensesOf(v).length" class="mt-4">
                <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">🧾 Despesas da visita <span v-if="expenseSum(v,'aprovada')>0" class="text-brand-700 normal-case tracking-normal">· {{ money(expenseSum(v,'aprovada')) }} em reembolsos aprovados</span></p>
                <div v-for="(e, i) in expensesOf(v)" :key="e.id || i" class="flex flex-wrap items-start gap-3 bg-slate-50 border border-slate-100 rounded-xl px-3.5 py-3 mt-2">
                  <img v-if="e.photo" :src="e.photo" alt="Comprovante" class="h-14 w-20 object-cover rounded-lg border border-slate-200 shrink-0">
                  <div class="min-w-0"><p class="text-sm font-bold">{{ e.desc }}</p><p class="text-xs text-slate-400">lançado às {{ e.time }} · <strong class="text-slate-600">{{ money(e.amount) }}</strong></p></div>
                  <div v-if="e.status==='pendente'" class="ml-auto flex gap-1.5 shrink-0">
                    <button @click="approveExpense(v,e)" class="bg-brand-700 hover:bg-brand-800 text-white text-xs font-extrabold px-3 py-2.5 rounded-lg">Aprovar</button>
                    <button @click="rejectExpense(v,e)" class="bg-white border border-slate-200 text-red-600 text-xs font-extrabold px-3 py-2.5 rounded-lg">Não reconhecer</button>
                  </div>
                  <span v-else-if="e.status==='aprovada'" class="ml-auto text-[11px] font-extrabold bg-brand-700 text-white px-2.5 py-1.5 rounded-full whitespace-nowrap shrink-0">✓ Reembolso aprovado</span>
                  <span v-else class="ml-auto text-[11px] font-extrabold bg-red-50 text-red-600 px-2.5 py-1.5 rounded-full whitespace-nowrap shrink-0">Não reconhecida</span>
                </div>
                <p class="text-xs text-slate-400 mt-2">Reembolso é integral ao acompanhante, sem taxa da plataforma.</p>
              </div>
              <p v-if="v.couponCode" class="text-xs font-bold text-brand-700 mt-3">Cupom {{ v.couponCode }} aplicado · você economizou {{ money(v.base - v.total) }}</p>
              <div v-if="v.recurrence" class="mt-3 flex flex-wrap items-center gap-2 bg-brand-50 border border-brand-100 rounded-xl px-3.5 py-2.5">
                <span class="text-sm font-bold text-brand-800">↻ Recorrência semanal · toda {{ weekdayLabel(v.recurrence.weekdayIdx) }} às {{ v.time }}</span>
                <button @click="cancelRecurrence(v)" class="ml-auto text-xs font-extrabold text-red-600 bg-white border border-red-100 px-3 py-2.5 rounded-lg hover:bg-red-50">Encerrar recorrência</button>
              </div>

              <div v-if="v.status==='aguardando' || v.status==='confirmada'" class="mt-3">
                <button @click="cancelVisit(v)" class="text-xs font-extrabold text-red-600 bg-red-50 hover:bg-red-100 px-3.5 py-2.5 rounded-lg transition">Cancelar visita</button>
                <span class="text-xs text-slate-400 ml-2">sem custo até o check-in</span>
              </div>
              <div v-if="v.status==='concluida'" class="mt-4 pt-4 border-t border-slate-100">
                <p v-if="v.checkinGeo" class="text-xs text-slate-500 mb-3">📍 Check-in validado por localização{{ v.checkinGeo.real ? ' (GPS)' : '' }} · permanência de <strong class="text-brand-800">{{ fmtDuration(durationOf(v)) }}</strong></p>
                <template v-if="v.rating">
                  <p class="text-sm"><span class="text-amber-500 text-lg tracking-wide">{{ stars(v.rating) }}</span> <span class="text-slate-500">sua avaliação</span></p>
                  <button @click="openReport(v)" class="mt-2.5 w-full bg-brand-50 hover:bg-brand-100 text-brand-800 font-bold text-sm py-3 rounded-xl">Ver relatório da visita</button>
                  <div class="grid grid-cols-2 gap-2 mt-2">
                    <button @click="toggleFavorite(palById(v.palId))" :class="['font-extrabold text-sm py-3 rounded-xl transition', palById(v.palId).favorite ? 'bg-rose-500 text-white' : 'bg-rose-50 text-rose-600 hover:bg-rose-100']">{{ palById(v.palId).favorite ? '♥ Favorito da família' : '♡ Favoritar ' + firstName(palName(v.palId)) }}</button>
                    <button @click="rebook(v)" class="bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm py-3 rounded-xl">↻ Agendar novamente</button>
                  </div>
                  <div v-if="!hasUpcomingRecurrence(v)" class="mt-3 bg-brand-50 border border-brand-100 rounded-2xl p-4">
                    <p class="text-sm text-brand-900"><strong>↻ Repetir toda {{ weekdayLabel(weekdayOf(v.date)) }} às {{ v.time }} com {{ firstName(palName(v.palId)) }}?</strong><br><span class="text-slate-600">A mesma companhia toda semana, sem precisar agendar de novo — o vínculo da Dona Helena continua.</span></p>
                    <div class="grid sm:grid-cols-2 gap-2 mt-3">
                      <button @click="createRecurrence(v,'semanal')" class="bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm py-3 rounded-xl shadow">Criar recorrência semanal</button>
                      <button @click="createRecurrence(v,'plano')" class="bg-white border-2 border-brand-600 text-brand-800 font-extrabold text-sm py-3 rounded-xl hover:bg-brand-50">Essencial · {{ money(planMonthlyTotal(planById('essencial'))) }}/mês</button>
                    </div>
                  </div>
                  <p v-else class="text-xs font-bold text-brand-700 mt-3">↻ Recorrência já ativa para {{ weekdayLabel(weekdayOf(v.date)) }} às {{ v.time }} com {{ firstName(palName(v.palId)) }} — a próxima visita da série está na sua lista.</p>
                  <div>
                  </div>
                </template>
                <template v-else>
                  <p class="text-sm font-bold">Como foi a visita?</p>
                  <div class="flex items-center gap-1 mt-1.5">
                    <button v-for="n in 5" :key="n" type="button" @mouseenter="ratingDraft[v.id]=n" @mouseleave="ratingDraft[v.id]=v.rating" @click="submitRating(v,n)" class="star-btn text-3xl leading-none" :class="(ratingDraft[v.id]||0) >= n ? 'text-amber-500' : 'text-slate-300'" :aria-label="'Avaliar com '+n+' estrelas'">★</button>
                    <span class="text-xs text-slate-400 ml-2">toque para avaliar</span>
                  </div>
                  <button @click="openReport(v)" class="mt-2.5 text-sm font-bold text-brand-700 underline">Ler o relatório primeiro</button>
                </template>
              </div>
            </article>
              </div>
            </section>
          
            <p v-if="!familiarVisits.length" class="text-sm text-slate-400 bg-white rounded-2xl p-6 text-center">Nenhuma visita ainda. Agende a primeira ao lado. 💚</p>
          </div>

          <div class="mt-5 bg-brand-800 text-white rounded-[22px] p-5 shadow-soft">
            <p class="font-extrabold">Por que as famílias confiam?</p>
            <ul class="text-sm text-teal-50/90 mt-2 space-y-1.5">
              <li>✓ RG/CPF, antecedentes (PF e estadual) e entrevista em vídeo</li>
              <li>✓ Check-in com horário e relatório da visita</li>
              <li>✓ Sem vínculo clínico: companhia e rotina, com segurança</li>
            </ul>
          </div>
        </div>
      </div>
    </section>

    <section v-if="view==='facil'" class="max-w-2xl mx-auto">
      <button @click="view='familiar'" class="font-bold text-brand-700">← Voltar ao painel da família</button>
      <div v-if="easyVisit" class="mt-4 bg-white rounded-[28px] shadow-lift border border-slate-100 p-6 sm:p-8 text-center pop">
        <p class="text-xl font-bold text-slate-500">Olá, {{ easyVisit.elder }} 👋</p>
        <h1 class="font-display text-4xl font-bold text-brand-900 mt-1">Sua visita</h1>
        <p class="text-2xl font-semibold mt-3 leading-snug">{{ serviceName(easyVisit.serviceId) }}<br><span class="text-lg text-slate-500 font-medium">{{ fmtWhen(easyVisit) }}</span></p>
        <div class="mt-7 flex flex-col items-center">
          <div :class="['relative w-28 h-28 shrink-0', easyPal.photo ? '' : 'rounded-full text-white font-display font-bold text-4xl flex items-center justify-center ring-8 ring-brand-50 '+easyPal.color]"><img v-if="easyPal.photo" :src="easyPal.photo" :alt="easyPal.name" class="w-28 h-28 rounded-full object-cover ring-8 ring-brand-50" @error="easyPal.photo=''"><span v-else class="w-28 h-28 rounded-full text-white font-display font-bold text-4xl flex items-center justify-center ring-8 ring-brand-50" :class="easyPal.color">{{ initials(easyPal.name) }}</span></div>
          <p class="text-3xl font-extrabold mt-3">{{ easyPal.name }}</p>
          <p class="text-lg text-slate-500">vai acompanhar você</p>
          <span class="mt-3 inline-flex text-sm font-extrabold px-3.5 py-2 rounded-full bg-brand-700 text-white">✓ Acompanhante verificado</span>
        </div>
        <div class="mt-7 bg-amber-50 border-2 border-amber-200 rounded-2xl p-5">
          <p class="font-bold text-xl">🔐 Código da visita</p>
          <p class="font-mono font-extrabold text-5xl sm:text-6xl tracking-[.2em] sm:tracking-[.3em] mt-2 text-brand-900 pl-2 sm:pl-3 break-all">{{ pinOf(easyVisit) }}</p>
          <p class="text-lg text-slate-600 mt-3">Confira esse código com o acompanhante <strong>antes de abrir a porta</strong>.</p>
        </div>
        <p class="mt-6 text-2xl">📍 {{ easyVisit.local }}</p>
        <p class="mt-1 text-lg text-slate-500">{{ (statusPill(easyVisit.status)||{}).label||'' }}</p>
        <div class="grid gap-3 mt-7">
          <a href="tel:+5567999991234" class="block text-center bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-2xl py-5 rounded-2xl shadow-lift">📞 Ligar para Mariana</a>
          <a href="tel:08005550199" class="block text-center bg-slate-800 hover:bg-slate-900 text-white font-extrabold text-2xl py-5 rounded-2xl shadow">🆘 Suporte Tá Perto</a>
          <a href="tel:190" class="block text-center bg-red-600 hover:bg-red-700 text-white font-extrabold text-2xl py-5 rounded-2xl shadow">🚨 Emergência — 190</a>
        </div>
        <p class="text-sm text-slate-400 mt-5">Em emergência real, ligue também para 190 ou 192.</p>
      </div>
      <p v-else class="mt-4 bg-white rounded-[28px] shadow-soft p-8 text-center text-lg text-slate-500">Nenhuma visita agendada no momento. Assim que a família agendar, o cartão do acompanhante aparece aqui.</p>
    </section>

    <section v-if="view==='pal'">
      <div class="flex flex-col md:flex-row md:items-end gap-4">
        <div>
          <p class="text-sm font-bold text-brand-700 uppercase tracking-wide">Painel do Acompanhante · “Pal” verificado</p>
          <h1 class="font-display text-3xl sm:text-4xl font-bold text-brand-900 mt-1">Olá, {{ firstName(currentPal.name) }} 👋</h1>
          <p class="text-slate-500 mt-1">Aceite chamados perto de você, faça check-in e envie o relatório para a família.</p>
        </div>
        <label class="md:ml-auto block">
          <span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Atuando como</span>
          <select v-model="currentPalId" class="mt-1 w-full md:w-80 rounded-xl border-2 border-slate-200 bg-white px-3.5 py-3 font-bold focus:border-brand-600 focus:outline-none">
            <option v-for="p in approvedPals" :key="p.id" :value="p.id">{{ p.name }} — {{ p.bairro }}</option>
          </select>
        </label>
        <button @click="toggleAvailability(currentPal)" :class="['w-full md:w-auto md:ml-auto px-5 py-3.5 rounded-xl font-extrabold text-sm shadow transition', isPalOnline(currentPal) ? 'bg-emerald-600 hover:bg-emerald-700 text-white' : 'bg-slate-200 hover:bg-slate-300 text-slate-600']">{{ isPalOnline(currentPal) ? '🟢 Online — recebendo chamados' : '⚪ Offline — pausado' }}</button>
      </div>

      <div class="grid sm:grid-cols-3 gap-4 mt-6">
        <div class="rounded-[24px] bg-gradient-to-br from-brand-700 to-brand-900 text-white p-6 shadow-lift">
          <p class="text-xs font-extrabold uppercase tracking-wide text-teal-100">Saldo a receber · 75% do valor</p>
          <p class="text-4xl font-extrabold mt-2">{{ money(palStats.saldo) }}</p>
          <p class="text-sm text-teal-50/80 mt-1.5">Soma das suas visitas concluídas nesta demo.</p>
          <p class="text-sm mt-2.5 font-semibold bg-white/10 rounded-xl px-3 py-2">🧾 + {{ money(palStats.reembAprov) }} em reembolsos aprovados · {{ money(palStats.reembPend) }} aguardando aprovação</p>
        </div>
        <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">Visitas concluídas</p>
          <p class="text-4xl font-extrabold mt-2 text-brand-800">{{ palStats.concluidas }}</p>
          <p class="text-sm text-slate-500 mt-1.5">Com relatório enviado à família.</p>
        </div>
        <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">Minha avaliação média</p>
          <p class="mt-2"><span class="text-4xl font-extrabold text-brand-800">{{ currentPal.rating.toFixed(1).replace('.',',') }}</span> <span class="text-amber-500 text-2xl">★</span></p>
          <p class="text-sm text-slate-500 mt-1.5">{{ currentPal.ratingCount }} avaliações de famílias</p>
        </div>
      </div>

      <div class="mt-5 bg-white rounded-[24px] border border-slate-100 shadow-soft p-5 sm:p-6">
        <div class="flex flex-wrap items-center gap-3">
          <h2 class="font-display text-xl font-bold text-brand-900">💳 Minha carteira</h2>
          <span class="ml-auto text-xs font-extrabold bg-brand-50 text-brand-800 px-3 py-1.5 rounded-full">consolidado</span>
        </div>
        <div class="grid sm:grid-cols-3 gap-3 mt-4 text-center">
          <div class="bg-slate-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-brand-800">{{ money(palWallet.totalReceber) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">a receber (visitas + reembolsos aprovados)</p></div>
          <div class="bg-amber-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-amber-600">{{ money(palWallet.pendenteAprovacao) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">aguardando aprovação da família</p></div>
          <div class="bg-slate-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-brand-700">{{ money(palWallet.saldoVisitas) }} <span class="text-sm font-bold text-slate-400">+ {{ money(palWallet.reembAprovado) }}</span></p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">visitas (75%) · reembolsos (100%)</p></div>
        </div>
        <div v-if="palPendingExpenses.length" class="mt-4 space-y-2">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">Despesas pendentes de aprovação ({{ palPendingExpenses.length }})</p>
          <div v-for="(x,i) in palPendingExpenses" :key="x.e.id || i" class="flex flex-wrap items-center gap-2 bg-amber-50 border border-amber-100 rounded-xl px-3.5 py-2.5 text-sm">
            <span class="font-bold truncate">{{ x.e.desc }}</span><span class="text-slate-400">· {{ serviceName(x.v.serviceId) }}</span><span class="ml-auto font-extrabold text-brand-800">{{ money(x.e.amount) }}</span>
          </div>
        </div>
        <p v-else class="text-sm text-slate-400 mt-3">Nenhuma despesa aguardando aprovação no momento. 🧾</p>
        <p class="text-xs text-slate-400 mt-3">Em produção, o saque via Pix entra aqui — pagamento fica como próximo passo.</p>
      </div>

      <div class="grid lg:grid-cols-5 gap-6 mt-6 items-start">
        <div class="lg:col-span-2">
          <h2 class="font-display text-2xl font-bold text-brand-900 px-1">📡 Radar de chamados</h2>
          <p class="text-sm text-slate-500 px-1 mt-1">{{ palRadar.length }} pedido(s) aguardando aceite para {{ firstName(currentPal.name) }}.</p>
          <div v-if="currentPal.checks && currentPal.checks.online===false" class="mt-4 bg-amber-50 border border-amber-200 rounded-2xl px-5 py-4 text-sm text-amber-900">⚪ Você está <strong>offline</strong> — novos chamados ficam pausados. Fique online para receber visitas da região.</div>
          <div class="space-y-4 mt-4">
            <article v-for="v in palRadar" :key="v.id" class="bg-white rounded-[22px] border-2 border-amber-200 shadow-soft p-5 pop">
              <div class="flex flex-wrap items-start justify-between gap-3">
                <p class="font-extrabold leading-snug">{{ serviceName(v.serviceId) }}</p>
                <span class="text-[11px] font-extrabold bg-amber-100 text-amber-800 px-2.5 py-1.5 rounded-full whitespace-nowrap">Novo chamado</span>
              </div>
              <p class="text-sm text-slate-500 mt-1">{{ fmtWhen(v) }} · {{ serviceDuration(v.serviceId) }}</p>
              <div class="grid grid-cols-2 gap-2 mt-3.5 text-sm">
                <p class="bg-slate-50 rounded-xl px-3 py-2">👵 <strong>{{ v.elder }}</strong>, {{ v.elderAge }}</p>
                <p class="bg-slate-50 rounded-xl px-3 py-2">📍 {{ v.distKm.toFixed(1).replace('.',',') }} km · {{ v.bairro }}</p>
                <p class="bg-slate-50 rounded-xl px-3 py-2 col-span-2">🏥 {{ v.local }}</p>
              </div>
              <p v-if="v.obs" class="text-sm text-slate-600 mt-3">“{{ v.obs }}”</p>
              <p v-if="v.recurrence" class="text-sm font-bold text-brand-800 bg-brand-50 border border-brand-100 rounded-xl px-3.5 py-2.5 mt-3">↻ Visita de recorrência · toda {{ weekdayLabel(v.recurrence.weekdayIdx) }} às {{ v.time }} — série da família. Ao concluir, a próxima é gerada automaticamente.</p>
              <p v-if="elderProfileOf(v.elder)" class="text-sm bg-brand-50 border border-brand-100 rounded-xl px-3.5 py-2.5 mt-3 text-slate-700">👵 {{ elderProfileOf(v.elder).mobilidade }}<br><span class="font-semibold text-amber-800">⚠️ {{ elderProfileOf(v.elder).cuidados }}</span></p>
              <div class="flex items-end justify-between mt-4 pt-4 border-t border-slate-100">
                <div><p class="text-[11px] font-extrabold uppercase tracking-wide text-slate-400">Você recebe (líquido)</p>
                  <p class="text-2xl font-extrabold text-brand-700">{{ money(v.payout) }}</p>
                  <p class="text-xs text-slate-400">de {{ money(v.total) }} pagos pela família</p></div>
              </div>
              <div class="grid grid-cols-[1fr,110px] gap-2 mt-4">
                <button @click="acceptVisit(v)" class="bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl shadow transition active:scale-[.99]">Aceitar visita</button>
                <button @click="declineVisit(v)" class="bg-white border-2 border-red-200 text-red-600 font-extrabold py-3.5 rounded-xl hover:bg-red-50 transition active:scale-[.99]">Recusar</button>
              </div>
            </article>
            <div v-if="!palRadar.length" class="bg-white rounded-[22px] border border-dashed border-slate-300 p-8 text-center">
              <p class="text-3xl">☕</p>
              <p class="font-bold mt-2">Nenhum chamado no seu radar</p>
              <p class="text-sm text-slate-500 mt-1">Quando a família agendar uma visita com você, ela aparece aqui na hora.</p>
            </div>
          </div>
        </div>

        <div class="lg:col-span-3">
          <h2 class="font-display text-2xl font-bold text-brand-900 px-1">Minha agenda</h2>
          <p class="text-sm text-slate-500 px-1 mt-1">Visitas aceitas por você. Faça check-in ao chegar e conclua com o relatório.</p>
          <div class="space-y-4 mt-4">
            <article v-for="v in palAgenda" :key="v.id" class="bg-white rounded-[22px] border border-slate-100 shadow-soft p-5 sm:p-6">
              <div class="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <p class="font-extrabold text-lg leading-snug">{{ serviceName(v.serviceId) }}</p>
                  <p class="text-sm text-slate-500 mt-0.5">{{ fmtWhen(v) }} · {{ serviceDuration(v.serviceId) }}</p>
                </div>
                <span :class="['text-[11px] font-extrabold px-2.5 py-1.5 rounded-full', (statusPill(v.status)||{}).cls||'']">{{ (statusPill(v.status)||{}).label||'' }}</span>
              </div>
              <div class="flex flex-col sm:flex-row gap-4 mt-4">
                <div class="flex items-center gap-3 sm:w-64 shrink-0">
                  <div :class="['relative w-14 h-14 shrink-0', elderProfileOf(v.elder) && elderProfileOf(v.elder).photo ? '' : 'rounded-full bg-warm-100 text-warm-600 font-display font-bold text-2xl flex items-center justify-center']"><img v-if="elderProfileOf(v.elder) && elderProfileOf(v.elder).photo" :src="elderProfileOf(v.elder).photo" :alt="v.elder" class="w-14 h-14 rounded-full object-cover ring-4 ring-brand-50"><span v-else class="w-14 h-14 rounded-full bg-warm-100 text-warm-600 font-display font-bold text-2xl flex items-center justify-center">{{ initials(v.elder) }}</span></div>
                  <div><p class="font-extrabold">{{ v.elder }}, {{ v.elderAge }}</p><p class="text-sm text-slate-500">Família: {{ v.client }}<span v-if="v.client==='Mariana' && secondaryActiveCount>0"> · +{{ secondaryActiveCount }} acompanham os relatórios</span></p></div>
                </div>
                <div class="text-sm text-slate-600 space-y-1">
                  <p>📍 {{ v.local }} · {{ v.bairro }} ({{ v.distKm.toFixed(1).replace('.',',') }} km)</p>
                  <p v-if="v.obs">💬 {{ v.obs }}</p>
                  <p>💰 Líquido para você: <strong class="text-brand-700">{{ money(v.payout) }}</strong></p>
                </div>
              </div>

              <div v-if="elderProfileOf(v.elder)" class="mt-4 bg-brand-50 border border-brand-100 rounded-2xl p-4">
                <p class="font-extrabold text-sm text-brand-900">👵 Perfil compartilhado pela família — {{ v.elder }}</p>
                <div class="grid sm:grid-cols-2 gap-x-4 gap-y-2 mt-2.5 text-sm text-slate-700">
                  <p><strong>Mobilidade:</strong> {{ elderProfileOf(v.elder).mobilidade }}</p>
                  <p><strong>Rotina:</strong> {{ elderProfileOf(v.elder).rotina }}</p>
                  <p class="sm:col-span-2"><strong>Preferências:</strong> {{ elderProfileOf(v.elder).preferencias }}</p>
                  <p class="sm:col-span-2 bg-amber-50 border border-amber-200 rounded-lg px-3 py-2"><strong>⚠️ Cuidados:</strong> {{ elderProfileOf(v.elder).cuidados }}</p>
                  <p class="sm:col-span-2"><strong>🏠 Casa:</strong> {{ elderProfileOf(v.elder).casa }}</p>
                </div>
              </div>
              <button v-if="v.status==='confirmada'" @click="checkIn(v)" class="mt-5 w-full bg-warm-500 hover:bg-warm-600 text-white font-extrabold py-3.5 rounded-xl shadow transition active:scale-[.99]">📍 Fazer check-in (iniciar visita)</button>

              <div v-if="v.status==='em_andamento'" class="mt-5 bg-brand-50 border border-brand-100 rounded-2xl p-4">
                <p class="font-extrabold text-brand-800 text-sm">✓ Check-in feito às {{ v.checkinAt }} — visita em andamento</p>
                <p v-if="v.checkinGeo" class="text-sm text-brand-700 mt-1.5">📍 Localização validada: {{ geoLabel(v) }}<br>⏱ Tempo de visita até agora: <strong>{{ fmtDuration(durationOf(v)) }}</strong></p>
                <p class="text-xs font-bold uppercase tracking-wide text-slate-400 mt-4 mb-2">Checklist rápido</p>
                <div class="space-y-2">
                  <label v-for="item in checklistItems" :key="item.key" class="flex items-center gap-3 bg-white rounded-xl px-3.5 py-3 cursor-pointer border border-slate-100">
                    <input type="checkbox" v-model="v.checklist[item.key]" class="w-5 h-5 accent-teal-700">
                    <span class="text-sm font-semibold" :class="v.checklist[item.key] ? 'text-brand-800' : 'text-slate-600'">{{ item.label }}</span>
                  </label>
                </div>
                <div class="mt-5 bg-white rounded-2xl border border-slate-100 p-4">
                  <p class="font-extrabold text-sm text-brand-900">📸 Atualizações em tempo real para a família</p>
                  <p class="text-xs text-slate-400 mt-0.5">Toque em uma frase pronta ou escreva a sua — aparece na hora para o filho(a).</p>
                  <div class="flex flex-wrap gap-2 mt-3">
                    <button v-for="q in quickUpdates" :key="q" @click="sendUpdate(v,q)" class="text-xs font-bold bg-brand-50 hover:bg-brand-100 text-brand-800 px-3 py-2.5 rounded-full transition active:scale-95">{{ q }}</button>
                  </div>
                  <div class="flex gap-2 mt-3">
                    <input v-model="timelineDraft[v.id]" @keyup.enter="sendCustom(v)" placeholder="Outra atualização... (ex.: Chegamos na farmácia)" class="flex-1 min-w-0 rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
                    <button @click="sendCustom(v)" class="bg-brand-700 hover:bg-brand-800 text-white font-bold text-sm px-4 rounded-xl shrink-0">Enviar</button>
                  </div>
                  <label class="mt-3 flex items-center justify-center gap-2 bg-slate-50 hover:bg-slate-100 border border-dashed border-slate-300 rounded-xl py-3 text-sm font-bold text-slate-600 cursor-pointer transition">
                    <span>📷 {{ timelinePhoto[v.id] ? 'Foto anexada ✓ — toque para trocar' : 'Adicionar foto à próxima atualização' }}</span>
                    <input type="file" accept="image/*" class="sr-only" @change="onPhoto($event, v)">
                  </label>
                  <img v-if="timelinePhoto[v.id]" :src="timelinePhoto[v.id]" alt="Prévia da foto" class="mt-2 h-24 w-36 object-cover rounded-xl border border-slate-200">
                  <ol v-if="timelineOf(v).length" class="mt-4 space-y-2 border-l-2 border-brand-100 ml-2 pl-4">
                    <li v-for="(e, i) in timelineOf(v)" :key="i" class="relative text-sm text-slate-700">
                      <span class="absolute -left-[21px] top-1.5 w-2.5 h-2.5 rounded-full bg-brand-600"></span>
                      <span class="font-extrabold text-brand-800">{{ e.time }}</span> — {{ e.text }}
                      <img v-if="e.photo" :src="e.photo" alt="Foto da visita" class="mt-1.5 h-20 w-28 object-cover rounded-xl border border-slate-200">
                    </li>
                  </ol>
                </div>
                <div class="mt-4 bg-white rounded-2xl border border-slate-100 p-4">
                  <p class="font-extrabold text-sm text-brand-900">🧾 Despesas e comprovantes</p>
                  <p class="text-xs text-slate-400 mt-0.5">Farmácia, estacionamento, compras… A família aprova e o valor volta para você como reembolso integral, sem taxa.</p>
                  <div class="grid sm:grid-cols-[1fr,150px] gap-2 mt-3">
                    <input v-model="ed(v).desc" placeholder="Ex.: Farmácia — medicamentos" class="min-w-0 rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
                    <input v-model="ed(v).amount" inputmode="decimal" placeholder="R$ 48,90" class="rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
                  </div>
                  <label class="mt-2.5 flex items-center justify-center gap-2 bg-slate-50 hover:bg-slate-100 border border-dashed border-slate-300 rounded-xl py-3 text-sm font-bold text-slate-600 cursor-pointer transition">
                    <span>📷 {{ expensePhoto[v.id] ? 'Comprovante anexado ✓ — toque para trocar' : 'Anexar foto do comprovante (opcional)' }}</span>
                    <input type="file" accept="image/*" class="sr-only" @change="onExpensePhoto($event, v)">
                  </label>
                  <img v-if="expensePhoto[v.id]" :src="expensePhoto[v.id]" alt="Comprovante" class="mt-2 h-24 w-36 object-cover rounded-xl border border-slate-200">
                  <button @click="addExpense(v)" class="mt-3 w-full bg-slate-800 hover:bg-slate-900 text-white font-extrabold text-sm py-3 rounded-xl transition active:scale-[.99]">Adicionar despesa para aprovação</button>
                  <div v-for="(e, i) in expensesOf(v)" :key="e.id || i" class="flex flex-wrap items-center gap-3 bg-slate-50 rounded-xl px-3.5 py-3 mt-2.5">
                    <img v-if="e.photo" :src="e.photo" alt="Comprovante" class="h-12 w-16 object-cover rounded-lg border border-slate-200 shrink-0">
                    <div class="min-w-0"><p class="text-sm font-bold truncate">{{ e.desc }}</p><p class="text-xs text-slate-400">{{ e.time }} · {{ money(e.amount) }}</p></div>
                    <span :class="['ml-auto text-[11px] font-extrabold px-2.5 py-1.5 rounded-full whitespace-nowrap', e.status==='aprovada' ? 'bg-brand-700 text-white' : (e.status==='pendente' ? 'bg-amber-100 text-amber-800' : 'bg-red-50 text-red-600')]">{{ e.status==='aprovada' ? '✓ Aprovada' : (e.status==='pendente' ? 'Aguardando família' : 'Não reconhecida') }}</span>
                    <button v-if="e.status==='pendente'" @click="removeExpense(v,e)" class="text-slate-300 hover:text-red-500 font-bold shrink-0" title="Remover despesa">✕</button>
                  </div>
                </div>
                <button @click="openConclude(v)" :disabled="!allChecked(v)" :class="['mt-4 w-full font-extrabold py-3.5 rounded-xl transition', allChecked(v) ? 'bg-brand-700 hover:bg-brand-800 text-white shadow' : 'bg-slate-200 text-slate-400 cursor-not-allowed']">
                  {{ allChecked(v) ? '✅ Concluir visita e enviar relatório' : 'Marque o checklist para concluir' }}
                </button>
              </div>
            </article>
            <p v-if="!palAgenda.length" class="text-sm text-slate-400 bg-white rounded-2xl p-6 text-center">Sua agenda está vazia. Aceite um chamado no radar para começar.</p>
          </div>

          <div v-if="palDone.length" class="mt-8">
            <h3 class="font-display text-xl font-bold text-brand-900 px-1">Concluídas por você</h3>
            <div class="space-y-3 mt-3">
              <div v-for="v in palDone" :key="v.id" class="bg-white rounded-2xl border border-slate-100 shadow-soft px-5 py-4 flex flex-wrap items-center gap-3">
                <span class="text-brand-700 font-extrabold">✓</span>
                <p class="text-sm"><strong>{{ serviceName(v.serviceId) }}</strong> <span class="text-slate-400">· {{ fmtDateOnly(v) }} · {{ v.elder }}</span></p>
                <span v-if="v.rating" class="text-amber-500 text-sm">{{ stars(v.rating) }}</span>
                <span class="ml-auto font-extrabold text-brand-700 text-sm">+ {{ money(v.payout) }}</span>
                <span v-if="expenseSum(v,'aprovada')>0" class="text-sm font-bold text-slate-500">+ {{ money(expenseSum(v,'aprovada')) }} de reembolso</span>
                <span v-if="v.checkinGeo" class="text-sm font-semibold text-slate-400">📍 {{ fmtDuration(durationOf(v)) }}</span>
              </div>
            </div>
          </div>
        </div>
      </div>
    </section>

    <section v-if="view==='admin'">
      <p class="text-sm font-bold text-brand-700 uppercase tracking-wide">Painel Admin · Gestão da plataforma</p>
      <h1 class="font-display text-3xl sm:text-4xl font-bold text-brand-900 mt-1">Visão geral do negócio</h1>
      <p class="text-slate-500 mt-1">Valores calculados das visitas <strong>concluídas</strong> — conclua uma visita no painel do Acompanhante e veja os números mudarem.</p>

      <div class="grid sm:grid-cols-2 lg:grid-cols-4 gap-4 mt-6">
        <div class="rounded-[24px] bg-gradient-to-br from-brand-700 to-brand-900 text-white p-6 shadow-lift">
          <p class="text-xs font-extrabold uppercase tracking-wide text-teal-100">GMV · movimentado</p>
          <p class="text-3xl font-extrabold mt-2">{{ money(admin.gmv) }}</p>
          <p class="text-sm text-teal-50/80 mt-1">Total pago pelas famílias (com cupons)</p>
        </div>
        <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">Receita da plataforma · 25%</p>
          <p class="text-3xl font-extrabold mt-2 text-warm-600">{{ money(admin.fee) }}</p>
          <p class="text-sm text-slate-500 mt-1">Taxa sobre visitas concluídas</p>
        </div>
        <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">Repasse aos Pals · 75%</p>
          <p class="text-3xl font-extrabold mt-2 text-brand-700">{{ money(admin.payout) }}</p>
          <p class="text-sm text-slate-500 mt-1">Líquido dos acompanhantes</p>
        </div>
        <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">Visitas no sistema</p>
          <p class="text-3xl font-extrabold mt-2 text-brand-800">{{ admin.total }}</p>
          <p class="text-sm mt-1"><span class="font-bold text-brand-700">{{ admin.concluidas }} concluídas</span> · <span class="font-bold text-amber-600">{{ admin.andamento }} em andamento</span> · <span class="font-bold text-slate-500">{{ admin.aguardando }} aguardando</span></p>
        </div>
      </div>

      <div class="mt-4 bg-white rounded-[24px] border border-slate-100 shadow-soft p-5 flex flex-col md:flex-row md:items-center gap-4">
        <span class="text-4xl">🧾</span>
        <div>
          <p class="font-extrabold text-brand-900">Despesas reembolsáveis das visitas</p>
          <p class="text-sm text-slate-500">Lançadas pelo acompanhante, aprovadas pela família. Reembolso integral ao Pal — <strong>sem taxa de 25%</strong> e fora do GMV de visitas.</p>
        </div>
        <div class="md:ml-auto min-w-0 flex flex-wrap gap-4 sm:gap-7 text-center">
          <div><p class="text-2xl font-extrabold text-brand-700">{{ money(reemb.aprovadas) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-0.5">Aprovadas</p></div>
          <div><p class="text-2xl font-extrabold text-amber-600">{{ money(reemb.pendentes) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-0.5">Aguardando aprovação</p></div>
          <div><p class="text-2xl font-extrabold text-red-500">{{ money(reemb.rejeitadas) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-0.5">Não reconhecidas</p></div>
        </div>
      </div>

      <div class="grid lg:grid-cols-5 gap-6 mt-6 items-start">
        <div class="lg:col-span-3 space-y-6">
          <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-5 sm:p-6">
            <div class="flex items-center gap-3 min-w-0">
              <h2 class="font-display text-xl font-bold text-brand-900">Monitoramento de visitas</h2>
              <span class="text-xs font-bold bg-red-50 text-red-600 px-2.5 py-1 rounded-full">● ao vivo</span>
            </div>
            <div class="flex flex-wrap gap-2 mt-4">
              <button v-for="f in adminFilters" :key="f.key" @click="adminFilter=f.key" :class="['text-xs font-extrabold px-3.5 py-2.5 rounded-full transition', adminFilter===f.key ? 'bg-brand-700 text-white' : 'bg-slate-100 text-slate-600 hover:bg-slate-200']">{{ f.label }}</button>
              <input v-model="adminSearch" placeholder="Buscar cliente, idoso, acompanhante, local..." class="flex-1 min-w-[180px] rounded-full border-2 border-slate-200 px-4 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
            </div>
            <div class="overflow-x-auto table-scroll min-w-0 max-w-full mt-4 -mx-1 px-1">
              <table class="w-full text-sm min-w-[560px] sm:min-w-[640px]">
                <thead><tr class="text-left text-[11px] uppercase tracking-wide text-slate-400 border-b border-slate-100">
                  <th class="py-2.5 pr-3">Cliente / Idoso</th><th class="py-2.5 pr-3">Acompanhante</th><th class="py-2.5 pr-3">Serviço</th>
                  <th class="py-2.5 pr-3 text-right">Total</th><th class="py-2.5 pr-3 text-right">Taxa 25%</th><th class="py-2.5">Status</th>
                </tr></thead>
                <tbody>
                  <tr v-if="!filteredVisits.length"><td colspan="6" class="py-6 text-center text-slate-400">Nenhuma visita encontrada para este filtro.</td></tr>
                  <tr v-for="v in filteredVisits" :key="v.id" class="border-b border-slate-50 hover:bg-slate-50/70">
                    <td class="py-3 pr-3"><strong>{{ v.client }}</strong><br><span class="text-slate-400">{{ v.elder }} · {{ fmtDateOnly(v) }}</span></td>
                    <td class="py-3 pr-3">{{ palName(v.palId) }}</td>
                    <td class="py-3 pr-3">{{ serviceName(v.serviceId) }}</td>
                    <td class="py-3 pr-3 text-right font-bold">{{ money(v.total) }}<br><span v-if="expenseSum(v,'aprovada')>0" class="text-xs font-bold text-brand-700">+ {{ money(expenseSum(v,'aprovada')) }} reembolso</span></td>
                    <td class="py-3 pr-3 text-right text-warm-600 font-bold">{{ money(v.fee) }}</td>
                    <td class="py-3"><span :class="['text-[11px] font-extrabold px-2 py-1 rounded-full whitespace-nowrap', (statusPill(v.status)||{}).cls||'']">{{ (statusPill(v.status)||{}).label||'' }}</span><br><span v-if="v.checkinGeo" class="text-[11px] font-bold text-slate-400">📍 GPS ✓ · {{ fmtDuration(durationOf(v)) }}</span><br><span v-if="v.recurrence" class="text-[11px] font-bold text-brand-700">↻ recorrência semanal</span><br><button v-if="v.status==='aguardando' || v.status==='confirmada'" @click="cancelVisit(v)" class="mt-1 text-[11px] font-extrabold text-red-600 hover:underline">Cancelar visita</button></td>
                  </tr>
                </tbody>
              </table>
            </div>
          </div>

          <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-5 sm:p-6">
            <div class="flex flex-wrap items-center gap-2">
              <h2 class="font-display text-xl font-bold text-brand-900">Planos oferecidos</h2>
              <span class="text-xs text-slate-400">valores usados no formulário da família · 25% plataforma / 75% Pal</span>
            </div>
            <div class="space-y-3 mt-4">
              <div v-for="pl in plans" :key="pl.id" class="rounded-2xl border border-slate-100 bg-slate-50/70 p-4">
                <div class="flex flex-wrap items-center gap-2.5">
                  <p class="font-extrabold text-brand-900">{{ pl.name }}</p>
                  <span v-if="planTag(pl)" class="text-[11px] font-extrabold bg-brand-700 text-white px-2.5 py-1 rounded-full">{{ planTag(pl) }}</span>
                  <span class="ml-auto font-extrabold text-brand-800">{{ pl.visits ? money(planMonthlyTotal(pl)) : money(pl.priceVisita) }} <span class="text-xs font-bold text-slate-400">{{ pl.visits ? pl.unit : '/ visita' }}</span></span>
                </div>
                <p class="text-sm text-slate-500 mt-1">{{ pl.desc }}</p>
                <p class="text-xs text-slate-400 mt-1.5">{{ pl.visits ? (pl.visits+' visitas/mês · '+money(pl.priceVisita)+'/2h · '+money(pl.priceConsulta)+'/3h') : ('2h '+money(pl.priceVisita)+' · consulta 3h '+money(pl.priceConsulta)) }} · receita 25% ≈ {{ money((pl.visits ? planMonthlyTotal(pl) : pl.priceVisita) * 0.25) }}</p>
                <button @click="startEditPlan(pl)" class="mt-3 text-xs font-extrabold bg-white border border-slate-200 hover:border-brand-600 px-3.5 py-2.5 rounded-xl">✏️ Editar plano</button>
                <div v-if="editingPlan.id===pl.id" class="mt-3 space-y-2 bg-white border border-brand-100 rounded-xl p-3.5">
                  <input v-model="editingPlan.name" class="w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm font-bold focus:border-brand-600 focus:outline-none" placeholder="Nome do plano">
                  <textarea v-model="editingPlan.desc" rows="2" class="w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none resize-none" placeholder="Descrição"></textarea>
                  <div class="grid grid-cols-2 sm:grid-cols-4 gap-2">
                    <label class="block"><span class="text-[11px] font-bold text-slate-400 uppercase">Visita 2h (R$)</span><input v-model="editingPlan.priceVisita" type="number" min="0" step="1" class="mt-1 w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none"></label>
                    <label class="block"><span class="text-[11px] font-bold text-slate-400 uppercase">Consulta 3h (R$)</span><input v-model="editingPlan.priceConsulta" type="number" min="0" step="1" class="mt-1 w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none"></label>
                    <label class="block"><span class="text-[11px] font-bold text-slate-400 uppercase">Visitas/mês</span><input v-model="editingPlan.visits" type="number" min="0" max="30" class="mt-1 w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none"></label>
                    <label class="block"><span class="text-[11px] font-bold text-slate-400 uppercase">Selo</span><input v-model="editingPlan.tag" class="mt-1 w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none" placeholder="mais escolhido"></label>
                  </div>
                  <div class="flex items-center gap-3">
                    <p class="text-sm">Total mensal: <strong class="text-brand-800">{{ money(planMonthlyTotal(editingPlan)) }}</strong> <span class="text-slate-400 text-xs">(calculado)</span></p>
                    <button @click="savePlan" class="ml-auto bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm px-5 py-3 rounded-xl">Salvar plano</button>
                  </div>
                </div>
              </div>
            </div>
          </div>

          <div class="bg-white rounded-[24px] border border-slate-100 shadow-soft p-5 sm:p-6">
            <h2 class="font-display text-xl font-bold text-brand-900">Parceiros locais · Clínicas em Dourados</h2>
            <div class="grid sm:grid-cols-3 gap-3 mt-4">
              <div v-for="pt in partners" :key="pt.id" class="rounded-2xl border border-slate-100 bg-slate-50/70 p-4">
                <p class="text-2xl">{{ pt.icon }}</p>
                <p class="font-extrabold mt-1.5 leading-tight">{{ pt.name }}</p>
                <p class="text-xs text-slate-500">{{ pt.bairro }}</p>
                <p class="mt-3"><span class="font-mono font-extrabold bg-brand-700 text-white text-xs px-2.5 py-1.5 rounded-lg tracking-wide">{{ pt.coupon }}</span> <span class="text-xs font-bold text-brand-700">−{{ pt.pct }}%</span></p>
                <p class="text-xs text-slate-500 mt-2.5"><strong class="text-slate-700">{{ pt.indications }}</strong> indicações geradas</p>
                <p class="text-xs text-slate-500 mt-1">{{ partnerStats(pt).usos }} uso(s) do cupom · {{ partnerStats(pt).faltasEvitadas }} falta(s) evitada(s)</p>
                <button @click="openPartnerReport(pt)" class="mt-3 w-full bg-brand-50 hover:bg-brand-100 text-brand-800 font-bold text-sm py-2.5 rounded-xl transition">📄 Relatório para a clínica</button>
                <div class="flex gap-2 mt-2">
                  <button @click="startEditPartner(pt)" class="flex-1 text-xs font-extrabold bg-white border border-slate-200 hover:border-brand-600 py-2.5 rounded-xl">✏️ Editar</button>
                  <button @click="removePartner(pt)" class="flex-1 text-xs font-extrabold text-red-600 bg-white border border-red-200 hover:bg-red-50 py-2.5 rounded-xl">Remover</button>
                </div>
                <div v-if="editingPartner.id===pt.id" class="mt-3 space-y-2 bg-white border border-brand-100 rounded-xl p-3">
                  <input v-model="editingPartner.name" class="w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none" placeholder="Nome da clínica">
                  <input v-model="editingPartner.bairro" class="w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none" placeholder="Bairro">
                  <div class="flex gap-2">
                    <input v-model="editingPartner.coupon" class="flex-1 min-w-0 uppercase rounded-lg border-2 border-slate-200 px-3 py-2 text-sm font-bold focus:border-brand-600 focus:outline-none" placeholder="CUPOM">
                    <input v-model="editingPartner.pct" type="number" min="0" max="90" class="w-20 rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none" placeholder="%">
                  </div>
                  <button @click="savePartner" class="w-full bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm py-2.5 rounded-lg">Salvar parceira</button>
                </div>
              </div>
            </div>
            <p class="text-xs text-slate-400 mt-3">Cupons usados em um agendamento contam como indicação para a clínica parceira.</p>
          </div>
        </div>

        <div class="lg:col-span-2 bg-white rounded-[24px] border border-slate-100 shadow-soft p-5 sm:p-6">
          <div class="flex flex-wrap items-center gap-2">
            <h2 class="font-display text-xl font-bold text-brand-900">Trust &amp; Safety</h2>
            <button @click="openPalForm" class="ml-auto bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm px-4 py-3 rounded-xl shadow">+ Novo acompanhante</button>
            <button @click="openElderForm('admin')" class="bg-white border-2 border-brand-600 text-brand-800 font-extrabold text-sm px-4 py-3 rounded-xl hover:bg-brand-50">+ Novo idoso</button>
          </div>
          <p class="text-sm text-slate-500 mt-1">Curadoria de acompanhantes antes de entrarem na plataforma.</p>
          <p class="text-xs bg-brand-50 border border-brand-100 text-brand-800 rounded-xl px-3.5 py-2.5 mt-3">🔒 O perfil do idoso (rotina, casa, contatos) é visível apenas para a família e para o acompanhante da visita — o Admin não acessa o conteúdo.</p>
          <p class="text-xs bg-slate-50 border border-slate-100 text-slate-600 rounded-xl px-3.5 py-2.5 mt-2">👨‍👩‍👧 Conta da Dona Helena: <strong>{{ familyMembers.length }} familiares</strong> ({{ secondaryActiveCount }} secundário(s) ativo(s) acompanhando relatórios e linha do tempo).</p>
          <div class="space-y-4 mt-5">
            <div v-for="p in pals" :key="p.id" class="rounded-2xl border-2 p-4" :class="p.status==='aprovado' ? 'border-slate-100' : 'border-amber-200 bg-amber-50/60'">
              <div class="flex items-center gap-3">
                <div :class="['relative w-11 h-11 shrink-0', p.photo ? '' : 'rounded-full text-white font-extrabold flex items-center justify-center '+p.color]"><img v-if="p.photo" :src="p.photo" :alt="p.name" class="w-11 h-11 rounded-full object-cover ring-2 ring-white" @error="p.photo=''"><span v-else class="w-11 h-11 rounded-full text-white font-extrabold flex items-center justify-center" :class="p.color">{{ initials(p.name) }}</span></div>
                <div class="min-w-0">
                  <p class="font-extrabold leading-tight truncate">{{ p.name }}, {{ p.age }}</p>
                  <p class="text-xs text-slate-500">{{ p.bairro }} · ★ {{ p.rating.toFixed(1).replace('.',',') }}</p>
                </div>
                <span :class="['ml-auto text-[11px] font-extrabold px-2.5 py-1.5 rounded-full whitespace-nowrap', palBadgeClass(p)]">{{ palBadgeText(p) }}</span>
              </div>
              <ul class="mt-3.5 space-y-1.5 text-sm">
                <li v-for="c in checkItems(p)" :key="c.label" class="flex items-center gap-2">
                  <span :class="['w-5 h-5 rounded-md flex items-center justify-center text-[11px] font-extrabold shrink-0', c.done ? 'bg-brand-600 text-white' : 'bg-slate-200 text-slate-400']">{{ c.done ? '✓' : '—' }}</span>
                  <span :class="c.done ? 'text-slate-700 font-semibold' : 'text-slate-400'">{{ c.label }}</span>
                </li>
              </ul>
              <div class="flex flex-wrap gap-2 mt-4">
                <button v-if="p.status!=='aprovado'" @click="approvePal(p)" class="flex-1 min-w-[150px] bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3 rounded-xl shadow transition active:scale-[.99]">Aprovar acompanhante</button>
                <button @click="startEditPal(p)" class="flex-1 min-w-[120px] bg-white border-2 border-slate-200 hover:border-brand-600 font-extrabold py-3 rounded-xl text-sm">✏️ Editar nome/bio</button>
                <button v-if="p.status==='aprovado'" @click="toggleBlockPal(p)" :class="['flex-1 min-w-[120px] font-extrabold py-3 rounded-xl text-sm transition', p.checks && p.checks.blocked ? 'bg-emerald-600 hover:bg-emerald-700 text-white' : 'bg-red-50 hover:bg-red-100 text-red-600 border border-red-200']">{{ p.checks && p.checks.blocked ? 'Desbloquear' : 'Bloquear' }}</button>
              </div>
              <div v-if="editingPal.id===p.id" class="mt-3 space-y-2 bg-white border border-brand-100 rounded-xl p-3">
                <input v-model="editingPal.name" class="w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none" placeholder="Nome">
                <textarea v-model="editingPal.bio" rows="2" class="w-full rounded-lg border-2 border-slate-200 px-3 py-2 text-sm focus:border-brand-600 focus:outline-none resize-none" placeholder="Bio curta"></textarea>
                <button @click="savePal" class="w-full bg-brand-700 hover:bg-brand-800 text-white font-extrabold text-sm py-2.5 rounded-lg">Salvar acompanhante</button>
              </div>
              <p v-else class="text-xs text-slate-400 mt-3">Visível para as famílias e no radar de chamados.</p>
            </div>
          </div>
        </div>
      </div>
    </section>
  </main></div>

  <footer class="border-t border-slate-200 bg-white">
    <div class="max-w-7xl mx-auto px-5 py-5 flex flex-col sm:flex-row gap-2 sm:items-center text-sm text-slate-400">
      <p><strong class="text-brand-800">Tá Perto</strong> · Companhia verificada em Dourados, MS — protótipo com dados fictícios.</p>
      <p class="sm:ml-auto">Fluxo da demo: Familiar agenda → Pal aceita → check-in → relatório → Admin fatura.</p>
    </div>
  </footer>

  <div v-if="showReport && reportVisit" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="showReport=false">
    <div class="bg-white w-full sm:max-w-lg rounded-t-[28px] sm:rounded-[28px] shadow-lift max-h-[92dvh] overflow-y-auto slide-up pb-[env(safe-area-inset-bottom)]">
      <div class="p-6 sm:p-7">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">Relatório da visita</p>
            <h3 class="font-display text-2xl font-bold text-brand-900 mt-1">{{ serviceName(reportVisit.serviceId) }}</h3>
            <p class="text-sm text-slate-500 mt-0.5">{{ fmtWhen(reportVisit) }} · com {{ palName(reportVisit.palId) }}</p>
          </div>
          <button @click="showReport=false" class="w-9 h-9 rounded-full bg-slate-100 hover:bg-slate-200 font-bold shrink-0">✕</button>
        </div>
        <div class="flex items-center gap-3 mt-5 bg-brand-50 rounded-2xl p-4">
          <div :class="['relative w-12 h-12 shrink-0', palById(reportVisit.palId).photo ? '' : 'rounded-full text-white font-extrabold flex items-center justify-center '+palById(reportVisit.palId).color]"><img v-if="palById(reportVisit.palId).photo" :src="palById(reportVisit.palId).photo" :alt="palName(reportVisit.palId)" class="w-12 h-12 rounded-full object-cover ring-2 ring-white" @error="palById(reportVisit.palId).photo=''"><span v-else class="w-12 h-12 rounded-full text-white font-extrabold flex items-center justify-center" :class="palById(reportVisit.palId).color">{{ initials(palName(reportVisit.palId)) }}</span></div>
          <div><p class="font-extrabold">{{ palName(reportVisit.palId) }} <span class="text-brand-700 text-xs">✓ verificado</span></p>
          <p class="text-sm text-slate-500">Check-in às {{ reportVisit.checkinAt || '—' }} · concluiu às {{ reportVisit.concludedAt || '—' }}<br><span v-if="reportVisit.checkinGeo">📍 {{ geoLabel(reportVisit) }} · permanência de <strong>{{ fmtDuration(durationOf(reportVisit)) }}</strong></span></p></div>
        </div>
        <ul class="mt-4 space-y-2 text-sm">
          <li v-for="item in checklistItems" :key="item.key" class="flex gap-2.5 items-center"><span class="w-5 h-5 rounded-md bg-brand-600 text-white text-[11px] font-extrabold flex items-center justify-center shrink-0">{{ reportVisit.checklist[item.key] ? '✓' : '—' }}</span><span :class="reportVisit.checklist[item.key] ? 'font-semibold text-slate-700' : 'text-slate-400'">{{ item.label }}</span></li>
        </ul>
        <div v-if="timelineOf(reportVisit).length" class="mt-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mb-2">Linha do tempo da visita</p>
          <ol class="space-y-2 border-l-2 border-brand-100 ml-2 pl-4">
            <li v-for="(e, i) in timelineOf(reportVisit)" :key="i" class="relative text-sm text-slate-700">
              <span class="absolute -left-[21px] top-1.5 w-2.5 h-2.5 rounded-full bg-brand-600"></span>
              <span class="font-extrabold text-brand-800">{{ e.time }}</span> — {{ e.text }}
              <img v-if="e.photo" :src="e.photo" alt="Foto da visita" class="mt-1.5 h-20 w-28 object-cover rounded-xl border border-slate-200">
            </li>
          </ol>
        </div>
        <div v-if="expensesOf(reportVisit).length" class="mt-6">
          <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mb-2">Despesas e comprovantes</p>
          <div v-for="(e, i) in expensesOf(reportVisit)" :key="e.id || i" class="flex flex-wrap items-center gap-3 bg-slate-50 border border-slate-100 rounded-xl px-3.5 py-3 mt-2">
            <img v-if="e.photo" :src="e.photo" alt="Comprovante" class="h-12 w-16 object-cover rounded-lg border border-slate-200 shrink-0">
            <div class="min-w-0"><p class="text-sm font-bold truncate">{{ e.desc }}</p><p class="text-xs text-slate-400">{{ e.time }} · {{ money(e.amount) }}</p></div>
            <span :class="['ml-auto text-[11px] font-extrabold px-2.5 py-1.5 rounded-full whitespace-nowrap shrink-0', e.status==='aprovada' ? 'bg-brand-700 text-white' : (e.status==='pendente' ? 'bg-amber-100 text-amber-800' : 'bg-red-50 text-red-600')]">{{ e.status==='aprovada' ? '✓ Reembolso aprovado' : (e.status==='pendente' ? 'Aguardando sua aprovação' : 'Não reconhecida') }}</span>
          </div>
        </div>
        <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mt-6 mb-2">Resumo para a família</p>
        <p class="bg-slate-50 border border-slate-100 rounded-2xl p-4 text-[15px] leading-relaxed text-slate-700">“{{ reportVisit.report }}”</p>
        <div v-if="reportVisit.rating" class="mt-5 flex items-center gap-2"><span class="text-amber-500 text-2xl tracking-wide">{{ stars(reportVisit.rating) }}</span><span class="text-sm text-slate-500">sua avaliação</span></div>
        <template v-else-if="viewerIsFamily">
          <p class="font-bold text-sm mt-6">Avaliar esta visita</p>
          <div class="flex gap-1 mt-1.5">
            <button v-for="n in 5" :key="n" @mouseenter="ratingDraft[reportVisit.id]=n" @mouseleave="ratingDraft[reportVisit.id]=reportVisit.rating" @click="submitRating(reportVisit,n)" class="star-btn text-4xl leading-none" :class="(ratingDraft[reportVisit.id]||0) >= n ? 'text-amber-500' : 'text-slate-300'">★</button>
          </div>
        </template>
        <button @click="showReport=false" class="mt-6 w-full bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl">Fechar</button>
      </div>
    </div>
  </div>

  <div v-if="showConclude && concludeVisit" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="showConclude=false">
    <form @submit.prevent="confirmConclude" class="bg-white w-full sm:max-w-lg rounded-t-[28px] sm:rounded-[28px] shadow-lift max-h-[92dvh] overflow-y-auto slide-up pb-[env(safe-area-inset-bottom)]">
      <div class="p-6 sm:p-7">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">Concluir visita</p>
            <h3 class="font-display text-2xl font-bold text-brand-900 mt-1">Relatório para a família</h3>
            <p class="text-sm text-slate-500 mt-0.5">{{ concludeVisit.elder }} · {{ serviceName(concludeVisit.serviceId) }}</p>
          </div>
          <button type="button" @click="showConclude=false" class="w-9 h-9 rounded-full bg-slate-100 hover:bg-slate-200 font-bold shrink-0">✕</button>
        </div>
        <label class="block mt-5">
          <span class="text-xs font-bold text-slate-500 uppercase tracking-wide">O que aconteceu na visita?</span>
          <textarea v-model="reportText" rows="4" required placeholder="Ex.: Consulta concluída sem atrasos, a Dra. entregou a receita e já deixei a Dona Helena em casa, com um café passado." class="mt-1.5 w-full rounded-2xl border-2 border-slate-200 px-4 py-3 focus:border-brand-600 focus:outline-none resize-none"></textarea>
        </label>
        <p class="text-xs text-slate-400 mt-2">A família lê este resumo, avalia a visita e o valor entra no seu saldo ({{ money(concludeVisit.payout) }}).</p>
        <div class="flex gap-2.5 mt-6">
          <button type="button" @click="showConclude=false" class="flex-1 bg-slate-100 hover:bg-slate-200 font-extrabold py-3.5 rounded-xl">Voltar</button>
          <button type="submit" class="flex-[2] bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl shadow">✅ Enviar e concluir</button>
        </div>
      </div>
    </form>
  </div>

  <div v-if="memberPreview" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="memberPreview=null">
    <div class="bg-white w-full sm:max-w-lg rounded-t-[28px] sm:rounded-[28px] shadow-lift max-h-[92dvh] overflow-y-auto slide-up pb-[env(safe-area-inset-bottom)]">
      <div class="p-6 sm:p-7">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">Pré-visualizar acesso do familiar</p>
            <h3 class="font-display text-2xl font-bold text-brand-900 mt-1">{{ memberPreview.name }}</h3>
            <p class="text-sm text-slate-500">{{ memberPreview.relation }} · {{ memberPreview.role==='principal' ? 'responsável principal' : 'familiar secundário' }} · {{ memberPreview.status==='ativo' ? 'acesso ativo' : 'convite pendente' }}</p>
          </div>
          <button @click="memberPreview=null" class="w-9 h-9 rounded-full bg-slate-100 hover:bg-slate-200 font-bold shrink-0">✕</button>
        </div>
        <div class="mt-5 space-y-3">
          <div v-if="memberPreview.perms.relatorios" class="bg-slate-50 border border-slate-100 rounded-2xl p-4">
            <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">🕘 Última visita — relatório e linha do tempo</p>
            <template v-if="previewLastVisit">
              <p class="font-bold text-sm mt-2">{{ serviceName(previewLastVisit.serviceId) }} · {{ fmtWhen(previewLastVisit) }}</p>
              <p class="text-sm text-slate-600 mt-1 leading-relaxed">“{{ previewLastVisit.report }}”</p>
              <p v-for="(e, i) in timelineOf(previewLastVisit).slice(0,3)" :key="i" class="text-sm text-slate-500 mt-1"><span class="font-extrabold text-brand-800">{{ e.time }}</span> — {{ e.text }}</p>
            </template>
            <p v-else class="text-sm text-slate-400 mt-2">Nenhuma visita concluída ainda.</p>
          </div>
          <p v-else class="bg-slate-50 border border-dashed border-slate-200 rounded-2xl p-4 text-sm text-slate-500">🔒 Relatórios e linha do tempo não são compartilhados com este familiar.</p>
          <div v-if="memberPreview.perms.despesas && previewLastVisit" class="bg-slate-50 border border-slate-100 rounded-2xl p-4">
            <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400">🧾 Despesas desta visita</p>
            <p class="text-sm text-slate-600 mt-1.5">Reembolsos aprovados: <strong class="text-brand-800">{{ money(expenseSum(previewLastVisit,'aprovada')) }}</strong> · aguardando aprovação: <strong>{{ money(expenseSum(previewLastVisit,'pendente')) }}</strong></p>
          </div>
          <p v-else-if="previewLastVisit" class="bg-slate-50 border border-dashed border-slate-200 rounded-2xl p-4 text-sm text-slate-500">🔒 Despesas e comprovantes não são compartilhados com este familiar.</p>
          <div v-if="memberPreview.perms.perfil && helenaProfile" class="bg-amber-50 border border-amber-200 rounded-2xl p-4">
            <p class="text-xs font-extrabold uppercase tracking-wide text-amber-700">⚠️ Perfil — cuidados importantes</p>
            <p class="text-sm text-amber-900 mt-1">{{ helenaProfile.cuidados }}</p>
          </div>
          <p v-else-if="helenaProfile" class="bg-slate-50 border border-dashed border-slate-200 rounded-2xl p-4 text-sm text-slate-500">🔒 O perfil da Dona Helena não é compartilhado com este familiar.</p>
          <p class="text-sm rounded-2xl px-4 py-3.5 font-semibold" :class="memberPreview.perms.aprovar ? 'bg-brand-50 text-brand-800' : 'bg-slate-50 text-slate-500 border border-dashed border-slate-200'">
            {{ memberPreview.perms.aprovar ? '✓ Pode aprovar despesas pendentes da família.' : 'Aprovação de despesas fica só com o responsável principal — este familiar apenas acompanha.' }}
          </p>
        </div>
        <button @click="memberPreview=null" class="mt-5 w-full bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl">Fechar pré-visualização</button>
      </div>
    </div>
  </div>

  
  <div v-if="showPalForm" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="showPalForm=false">
    <form @submit.prevent="submitPalForm" class="bg-white w-full sm:max-w-2xl rounded-t-[28px] sm:rounded-[28px] shadow-lift max-h-[92dvh] overflow-y-auto slide-up">
      <div class="p-6 sm:p-7 pb-[env(safe-area-inset-bottom)]">
        <div class="flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">Novo cadastro · Admin</p>
            <h3 class="font-display text-2xl font-bold text-brand-900 mt-1">Cadastrar acompanhante</h3>
            <p class="text-sm text-slate-500 mt-1">A foto pode ser um link (https…) — se falhar, voltam as iniciais.</p>
          </div>
          <button type="button" @click="showPalForm=false" class="w-9 h-9 rounded-full bg-slate-100 hover:bg-slate-200 font-bold shrink-0">✕</button>
        </div>
        <div class="flex items-center gap-4 mt-5">
          <img v-if="palForm.photo" :src="palForm.photo" alt="Prévia" class="w-16 h-16 rounded-full object-cover ring-4 ring-brand-50 shrink-0">
          <div v-else class="w-16 h-16 rounded-full bg-brand-50 text-brand-700 font-display font-bold text-xl flex items-center justify-center shrink-0">{{ initials(palForm.name || '?') }}</div>
<div class="flex-1 min-w-0">
            <span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Foto (upload ou URL)</span>
            <div class="flex flex-wrap gap-2 mt-1">
              <label class="cursor-pointer bg-brand-700 hover:bg-brand-800 text-white text-sm font-extrabold px-4 py-2.5 rounded-xl">📷 Enviar foto<input type="file" accept="image/*" class="sr-only" @change="onAvatarFile($event, {kind:'pal', name: palForm.name, apply: function(u){ if(u) palForm.photo = u; }})"></label>
              <input v-model="palForm.photo" placeholder="…ou cole a URL https://" class="flex-1 min-w-[180px] rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
            </div>
            <p class="text-[11px] text-slate-400 mt-1">A imagem é redimensionada e salva no bucket (upload só admin) <code>fotos/acompanhantes</code>.</p>
          </div>
        </div>
        <div class="grid sm:grid-cols-2 gap-3 mt-4">
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Nome completo *</span><input v-model="palForm.name" required placeholder="Ex.: Ana Beatriz Lima" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <div class="grid grid-cols-3 gap-2">
            <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Idade</span><input v-model="palForm.age" type="number" min="16" max="90" placeholder="25" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3 py-2.5 focus:border-brand-600 focus:outline-none"></label>
            <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Bairro</span><input v-model="palForm.bairro" placeholder="Centro" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-2.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
            <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Dist. km</span><input v-model="palForm.distKm" inputmode="decimal" placeholder="2,0" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-2.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          </div>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Telefone/WhatsApp</span><input v-model="palForm.phone" placeholder="(67) 99999-0000" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">E-mail</span><input v-model="palForm.email" type="email" placeholder="nome@email.com" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block sm:col-span-2"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Bio / interesses</span><textarea v-model="palForm.bio" rows="2" placeholder="Ex.: Estudante de Enfermagem · boa com tecnologia e conversas" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none resize-none"></textarea></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Cor do avatar (fallback)</span><select v-model="palForm.color" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3 py-2.5 bg-white font-bold focus:border-brand-600 focus:outline-none"><option value="bg-teal-600">Verde-azulado</option><option value="bg-rose-500">Rosa</option><option value="bg-indigo-600">Índigo</option><option value="bg-sky-600">Azul</option><option value="bg-amber-500">Âmbar</option></select></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Status inicial</span><select v-model="palForm.status" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3 py-2.5 bg-white font-bold focus:border-brand-600 focus:outline-none"><option value="pendente">Pendente (curadoria)</option><option value="aprovado">Aprovado</option></select></label>
        </div>
        <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mt-6">Verificação (Trust &amp; Safety)</p>
        <div class="grid sm:grid-cols-3 gap-2 mt-2">
          <label class="flex items-center gap-2.5 bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-3 cursor-pointer"><input type="checkbox" v-model="palForm.checks.rg" class="w-5 h-5 accent-teal-700"><span class="text-sm font-semibold">RG / CPF verificado</span></label>
          <label class="flex items-center gap-2.5 bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-3 cursor-pointer"><input type="checkbox" v-model="palForm.checks.antecedentes" class="w-5 h-5 accent-teal-700"><span class="text-sm font-semibold">Antecedentes PF/estadual</span></label>
          <label class="flex items-center gap-2.5 bg-slate-50 border border-slate-200 rounded-xl px-3.5 py-3 cursor-pointer"><input type="checkbox" v-model="palForm.checks.entrevista" class="w-5 h-5 accent-teal-700"><span class="text-sm font-semibold">Entrevista em vídeo</span></label>
        </div>
        <div class="flex gap-2.5 mt-6">
          <button type="button" @click="showPalForm=false" class="flex-1 bg-slate-100 hover:bg-slate-200 font-extrabold py-3.5 rounded-xl">Cancelar</button>
          <button type="submit" class="flex-[2] bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl shadow">Salvar acompanhante</button>
        </div>
      </div>
    </form>
  </div>

  <div v-if="showElderForm" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="showElderForm=false">
    <form @submit.prevent="submitElderForm" class="bg-white w-full sm:max-w-2xl rounded-t-[28px] sm:rounded-[28px] shadow-lift max-h-[92dvh] overflow-y-auto slide-up">
      <div class="p-6 sm:p-7 pb-[env(safe-area-inset-bottom)]">
        <div class="flex items-start justify-between gap-3">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">{{ elderFormSource==='familiar' ? 'Novo cadastro · Familiar' : 'Novo cadastro · Admin' }}</p>
            <h3 class="font-display text-2xl font-bold text-brand-900 mt-1">Cadastrar idoso</h3>
            <p class="text-sm text-slate-500 mt-1">Rotina, preferências e casa ficam visíveis só para a família e o acompanhante da visita.</p>
          </div>
          <button type="button" @click="showElderForm=false" class="w-9 h-9 rounded-full bg-slate-100 hover:bg-slate-200 font-bold shrink-0">✕</button>
        </div>
        <div class="flex items-center gap-4 mt-5">
          <img v-if="elderForm.photo" :src="elderForm.photo" alt="Prévia do idoso" class="w-16 h-16 rounded-full object-cover ring-4 ring-brand-50 shrink-0" @error="elderForm.photo=''">
          <div v-else class="w-16 h-16 rounded-full bg-amber-100 text-amber-700 font-display font-bold text-xl flex items-center justify-center shrink-0">{{ initials(elderForm.elder || '?') }}</div>
          <div class="flex-1 min-w-0">
            <span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Foto do idoso</span>
            <div class="flex flex-wrap gap-2 mt-1">
              <label class="cursor-pointer bg-brand-700 hover:bg-brand-800 text-white text-sm font-extrabold px-4 py-2.5 rounded-xl">📷 Enviar foto<input type="file" accept="image/*" class="sr-only" @change="onAvatarFile($event, {kind:'elder', name: elderForm.elder, apply: function(u){ if(u) elderForm.photo = u; }})"></label>
              <input v-model="elderForm.photo" placeholder="…ou cole a URL https://" class="flex-1 min-w-[180px] rounded-xl border-2 border-slate-200 px-3.5 py-2.5 text-sm focus:border-brand-600 focus:outline-none">
            </div>
            <p class="text-[11px] text-slate-400 mt-1">Salva no bucket <code>fotos/idosos</code> e aparece na agenda do acompanhante.</p>
          </div>
        </div>

        <div class="grid sm:grid-cols-[1fr,120px,1fr] gap-3 mt-5">
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Nome *</span><input v-model="elderForm.elder" required placeholder="Ex.: Dona Clara" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Idade</span><input v-model="elderForm.age" type="number" min="50" max="110" placeholder="72" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Bairro</span><input v-model="elderForm.bairro" placeholder="Jardim América" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
        </div>
        <div class="grid sm:grid-cols-2 gap-3 mt-3">
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Mobilidade</span><input v-model="elderForm.mobilidade" placeholder="Ex.: Anda bem, ritmo tranquilo" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Rotina</span><input v-model="elderForm.rotina" placeholder="Ex.: Café às 8h · novela das 21h" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Preferências</span><input v-model="elderForm.preferencias" placeholder="Ex.: Adora conversar e jogar dominó" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
          <label class="block"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Cuidados importantes</span><input v-model="elderForm.cuidados" placeholder="Ex.: Não pegar sol · levar documento" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
        </div>
        <label class="block mt-3"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Casa — informações práticas</span><textarea v-model="elderForm.casa" rows="2" placeholder="Ex.: Chave com a vizinha · caixinha de remédio na cozinha" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none resize-none"></textarea></label>
        <label class="block mt-3"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Contatos (um por linha: Nome | Telefone)</span><textarea v-model="elderForm.contactsText" rows="3" placeholder="Mariana (filha) | (67) 99999-1234&#10;Clínica Dourados Odontologia | (67) 3422-0000" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none resize-none font-mono text-sm"></textarea></label>
        <p class="text-xs text-slate-400 mt-1.5">Linhas sem telefone válido são ignoradas. Os contatos viram botões de ligação no perfil.</p>
        <div class="flex gap-2.5 mt-6">
          <button type="button" @click="showElderForm=false" class="flex-1 bg-slate-100 hover:bg-slate-200 font-extrabold py-3.5 rounded-xl">Cancelar</button>
          <button type="submit" class="flex-[2] bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl shadow">Salvar idoso</button>
        </div>
      </div>
    </form>
  </div>

<div v-if="showLogin" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="showLogin=false">
    <form @submit.prevent="supabaseLogin" class="bg-white w-full sm:max-w-md rounded-t-[28px] sm:rounded-[28px] shadow-lift p-6 slide-up pb-[env(safe-area-inset-bottom)]">
      <p class="text-3xl">🔐</p>
      <h3 class="font-display text-2xl font-bold text-brand-900 mt-2">Entrar no Tá Perto</h3>
      <p class="text-sm text-slate-500 mt-1">Use o <strong>e-mail e a senha</strong> criados no Supabase (Authentication → Users). Sem conta, o app continua em <strong>modo demonstração</strong>.</p>
      <label class="block mt-5"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">E-mail</span><input v-model="loginForm.email" type="email" required placeholder="voce@exemplo.com" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
      <label class="block mt-3"><span class="text-xs font-bold text-slate-500 uppercase tracking-wide">Senha</span><input v-model="loginForm.password" type="password" required placeholder="••••••••" class="mt-1 w-full rounded-xl border-2 border-slate-200 px-3.5 py-2.5 focus:border-brand-600 focus:outline-none"></label>
      <p v-if="loginError" class="text-sm font-semibold text-red-600 mt-3">{{ loginError }}</p>
      <div class="flex gap-2.5 mt-6">
        <button type="button" @click="showLogin=false" class="flex-1 bg-slate-100 hover:bg-slate-200 font-extrabold py-3.5 rounded-xl">Cancelar</button>
        <button type="submit" class="flex-[2] bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl shadow">Entrar</button>
      </div>
    </form>
  </div>


  <div v-if="showPartnerReport && reportPartner" class="fixed inset-0 z-[80] bg-slate-900/60 backdrop-blur-sm flex items-end sm:items-center justify-center p-0 sm:p-4" @click.self="showPartnerReport=false">
    <div class="bg-white w-full sm:max-w-lg rounded-t-[28px] sm:rounded-[28px] shadow-lift max-h-[92dvh] overflow-y-auto slide-up pb-[env(safe-area-inset-bottom)]">
      <div class="p-6 sm:p-7">
        <div class="flex flex-wrap items-start justify-between gap-3">
          <div>
            <p class="text-xs font-extrabold uppercase tracking-wide text-brand-700">Relatório para clínica parceira</p>
            <h3 class="font-display text-2xl font-bold text-brand-900 mt-1">{{ reportPartner.icon }} {{ reportPartner.name }}</h3>
            <p class="text-sm text-slate-500">{{ reportPartner.bairro }}, Dourados · cupom <span class="font-mono font-extrabold text-brand-700">{{ reportPartner.coupon }}</span> (−{{ reportPartner.pct }}%)</p>
          </div>
          <button @click="showPartnerReport=false" class="w-9 h-9 rounded-full bg-slate-100 hover:bg-slate-200 font-bold shrink-0">✕</button>
        </div>
        <div class="grid grid-cols-2 gap-3 mt-5 text-center">
          <div class="bg-slate-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-brand-800">{{ reportPartner.indications }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">Indicações registradas</p></div>
          <div class="bg-brand-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-brand-700">{{ partnerStats(reportPartner).faltasEvitadas }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">Faltas evitadas</p></div>
          <div class="bg-slate-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-brand-800">{{ partnerStats(reportPartner).usos }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">Usos do cupom (demo)</p></div>
          <div class="bg-slate-50 rounded-2xl p-4"><p class="text-2xl font-extrabold text-warm-600">{{ money(partnerStats(reportPartner).economia) }}</p><p class="text-[11px] font-bold uppercase tracking-wide text-slate-400 mt-1">Economia aos pacientes</p></div>
        </div>
        <div class="mt-4 bg-brand-50 border border-brand-100 rounded-2xl p-4">
          <div class="flex flex-wrap items-center gap-2">
            <p class="font-extrabold text-brand-900 text-sm">📊 Resumo do período</p>
            <div class="ml-auto flex bg-white border border-brand-100 p-0.5 rounded-full">
              <button @click="period='semanal'" :class="['px-3 py-1.5 rounded-full text-xs font-extrabold transition', period==='semanal' ? 'bg-brand-700 text-white' : 'text-brand-800']">Semanal</button>
              <button @click="period='mensal'" :class="['px-3 py-1.5 rounded-full text-xs font-extrabold transition', period==='mensal' ? 'bg-brand-700 text-white' : 'text-brand-800']">Mensal</button>
            </div>
          </div>
          <p class="text-sm text-slate-700 mt-2.5"><strong>{{ periodCoupon(reportPartner).usos }}</strong> uso(s) do cupom {{ reportPartner.coupon }} no período · <strong>{{ periodCoupon(reportPartner).concluidas }}</strong> paciente(s) que compareceram · <strong>{{ money(periodCoupon(reportPartner).economia) }}</strong> de economia gerada. O texto copiado abaixo já inclui este recorte.</p>
        </div>
        <div class="mt-4 bg-slate-900 text-teal-100 rounded-2xl px-4 py-3.5 font-mono text-sm break-all">🔗 apoiosenior.app/parceiro/{{ reportPartner.coupon }}</div>
        <p class="text-xs font-extrabold uppercase tracking-wide text-slate-400 mt-5 mb-2">Texto pronto para enviar à clínica</p>
        <p class="whitespace-pre-line select-all bg-slate-50 border border-slate-100 rounded-2xl p-4 text-sm leading-relaxed text-slate-700">{{ partnerSummary }}</p>
        <div class="flex gap-2.5 mt-5">
          <button @click="copyPartnerReport" class="flex-[2] bg-brand-700 hover:bg-brand-800 text-white font-extrabold py-3.5 rounded-xl shadow">📋 Copiar resumo</button>
          <button @click="showPartnerReport=false" class="flex-1 bg-slate-100 hover:bg-slate-200 font-extrabold py-3.5 rounded-xl">Fechar</button>
        </div>
      </div>
    </div>
  </div>
</template>
