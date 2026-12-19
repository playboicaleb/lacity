const repo='playboicaleb/lacity', base='https://api.github.com/repos/'+repo
const $=id=>document.getElementById(id)
let key='',timer,active,busy=false
const storage='lc:pedido:1'
async function call(path,method='GET',data){
 const res=await fetch(base+path,{signal:AbortSignal.timeout(45000),method,cache:'no-store',redirect:'error',credentials:'omit',
 headers:{Accept:'application/vnd.github+json',...(key?{Authorization:'Bearer '+key}:{}),...(data?{'Content-Type':'application/json'}:{})},
 body:data?JSON.stringify(data):undefined})
 if(!res.ok){
  if(res.status===401)key=''
  throw Error(({401:'Acceso vencido. Conecta GitHub otra vez.',403:'Tu cuenta no tiene permiso para este paso o alcanzó su límite.',409:'El cambio se actualizó. Revisa el estado antes de confirmar.',405:'GitHub aún no permite fusionar este cambio.',422:'GitHub rechazó el pedido. Revisa si ya existe.'})[res.status]||'GitHub no respondió. Consulta el estado antes de repetir.')
 }
 return res.json()
}
function save(){
 try{localStorage.setItem(storage,JSON.stringify(active))}catch{}
}
function status(text,poll=false){
 clearTimeout(timer)
 $('job').hidden=false;$('jobStatus').textContent=text
 if(poll&&active){
  active.since??=Date.now()
  if(Date.now()-active.since>1800000){$('jobStatus').textContent+=' · Seguimiento pausado. Actualiza el estado sin repetir el pedido.';return}
 }
 if(poll)timer=setTimeout(refresh,22000)
}
function connect(){
 if(key)return true
 $('auth').open=true;$('access').focus()
 status('Conecta tu cuenta para continuar. Después pulsa el botón de nuevo.')
 return false
}
function validPR(p){
 return p?.base?.ref==='main'&&p.head.repo?.full_name===repo&&p.head.ref==='claude/vehiculos-'+active.issue&&p.body?.includes('issue #'+active.issue+')')&&p.title===active.title?.replace('Vehículo: ','Vehículos: ')
}
async function refresh(){
 if(!active||busy)return
 busy=true;$('confirmJob').hidden=$('makePR').hidden=true
 try{
  if(active.sha){
   const runs=await call('/actions/runs?head_sha='+active.sha+'&event=push')
   const publish=runs.workflow_runs.find(r=>r.name==='Publicar en Roblox')
   if(publish?.conclusion==='success'){
    const {jobs}=await call('/actions/runs/'+publish.id+'/jobs')
    const uploaded=jobs.some(j=>j.steps?.some(s=>s.name==='Publicar'&&s.conclusion==='success'))
    status(uploaded?'Publicado en Roblox · '+active.name+'. Entra en un servidor nuevo.':'El cambio se fusionó, pero no consta el envío a Roblox. Revisa la configuración del despliegue. No repitas el pedido.')
   }
   else if(publish?.conclusion)status('La actualización requiere revisión. No vuelvas a enviar el coche.')
   else status('Cambios aceptados. Esperando confirmación de Roblox…',true)
   return
  }
  const issue=await call('/issues/'+active.issue)
  if(issue.state==='open'){status('Pedido #'+active.issue+' enviado · preparando y comprobando el coche…',true);return}
  const list=await call('/pulls?state=all&base=main&head=playboicaleb:claude/vehiculos-'+active.issue)
  const pr=list.find(validPR)
  if(!pr){
   const comments=await call('/issues/'+active.issue+'/comments')
   const msg=comments.filter(c=>c.user.login==='github-actions[bot]').at(-1)?.body||''
   if(msg.includes('/compare/main...')&&issue.user.login===active.owner){
    $('makePR').hidden=false;status('Modelo procesado. Pulsa Preparar confirmación.');return
   }
   status((msg.includes('no es un ZIP')?'La descarga falló con el validador anterior. Vuelve a abrir el GLB y envíalo desde el taller actualizado.':msg.split('[Registro]')[0].trim()).slice(0,600)||'El pedido se cerró sin crear una propuesta.');return
  }
  if(pr.merged_at){active.sha=pr.merge_commit_sha;save();status('Verificando el despliegue…',true);return}
  if(pr.state!=='open'){status('Cambio cerrado sin publicar.');return}
  const files=await call('/pulls/'+pr.number+'/files?per_page=100')
  if(pr.changed_files!==files.length||!files.length||files.length>=100||files.some(f=>f.status==='removed'||!['src/shared/Config/Vehiculos.json','src/shared/Config/ModKits.json','vehiculos/historial/'+active.id+'.json'].includes(f.filename)&&!['recetas','materiales',...(active.title?.startsWith('Vehículo: prueba ')?['pruebas']:[])].some(folder=>f.filename.startsWith('vehiculos/'+folder+'/'+active.id+'/')))){
   status('El cambio incluye archivos inesperados. Se requiere revisión en GitHub.');return
  }
  active.pr=pr.number;active.head=pr.head.sha;save()
  status('Listo para publicar · '+active.name+' ('+active.id+') · PR #'+pr.number+'. Confirmar actualiza el juego.')
  $('confirmJob').hidden=false
 }catch(e){status(e.message)}finally{busy=false}
}
export function direct(title,body,p){
 if(busy)return
 if(active){status('Ya tienes un pedido guardado. Consulta su estado o quítalo del panel antes de continuar.');refresh();return}
 if(!connect())return
 busy=true;$('pubGo').disabled=true
 status('Enviando el pedido a GitHub…')
 call('/issues','POST',{title,body}).then(issue=>{
  active={issue:issue.number,owner:issue.user.login,name:p.name?[p.brand,p.name].filter(Boolean).join(' '):title,id:p.id,title}
  save();status('Pedido #'+issue.number+' enviado. Te avisaremos aquí.',true)
 }).catch(e=>status(e.message+' Si se cortó la conexión, comprueba si ya se envió.')).finally(()=>{busy=false;$('pubGo').disabled=false})
}
export function install(){
 // «Recordar en este dispositivo»: el token queda solo en este navegador (nunca en el repo ni en el pedido)
 try{key=localStorage.getItem('lc:gh')||''}catch{}
 if(key){$('auth').open=false;$('authLabel').textContent='Acceso cargado · desconectar o cambiar'}
 $('setAccess').onclick=()=>{
  key=$('access').value.trim();$('access').value=''
  try{if(key&&$('rememberAccess')?.checked)localStorage.setItem('lc:gh',key);else localStorage.removeItem('lc:gh')}catch{}
  $('auth').open=!key;$('authLabel').textContent=key?'Acceso cargado · desconectar o cambiar':'Conectar GitHub'
  if(active)refresh()
 }
 $('recoverJob').onclick=async()=>{
  if(busy)return
  const n=Number($('recoverNumber').value)
  if(!Number.isSafeInteger(n)||n<1){status('Escribe el número de un pedido válido.');return}
  if(active&&n!==active.issue){status('Quita el pedido actual del panel antes de cargar otro.');return}
  busy=true
  try{
   const issue=await call('/issues/'+n)
   const found=issue.title.match(/^Vehículo: (publicar|actualizar|ocultar|restaurar|revertir|renombrar|clasificar|apariencia|modkit|prueba) ([A-Za-z0-9_]+)$/)
   if(!found)throw Error('Ese número no corresponde a un pedido de vehículo.')
   active={issue:n,owner:issue.user.login,name:found[2],id:found[2],title:issue.title}
   save()
  }catch(e){status(e.message);return}finally{busy=false}
  refresh()
 }
 $('refreshJob').onclick=()=>{if(active)active.since=Date.now();return refresh()}
 $('clearJob').onclick=()=>{
  if(busy)return
  active=null;save();clearTimeout(timer);$('job').hidden=true;$('confirmJob').hidden=$('makePR').hidden=true
 }
 $('makePR').onclick=async()=>{
  if(busy||!active||!connect())return
  busy=true;$('makePR').hidden=true
  try{
   await call('/pulls','POST',{title:'Vehículos: '+active.title.split(': ').pop(),base:'main',head:'claude/vehiculos-'+active.issue,body:'Pedido del taller (issue #'+active.issue+').'})
   status('Preparando la confirmación…',true)
  }catch(e){status(e.message)}finally{busy=false}
 }
 $('confirmJob').onclick=async()=>{
  if(busy||!active?.pr||!connect())return
  busy=true;$('confirmJob').hidden=true
  try{
   const pr=await call('/pulls/'+active.pr)
   if(!validPR(pr)||pr.head.sha!==active.head)throw Error('Cambio actualizado. Consulta el estado otra vez.')
   const r=await call('/pulls/'+active.pr+'/merge','PUT',{sha:active.head,merge_method:'squash'})
   if(!r.merged)throw Error('No se pudo confirmar.')
   active.sha=r.sha;save();status('Publicando en Roblox…',true)
  }catch(e){status(e.message)}finally{busy=false}
 }
 try{
  const saved=JSON.parse(localStorage.getItem(storage))
  if(saved&&Number.isSafeInteger(saved.issue)&&/^[A-Za-z0-9_]+$/.test(saved.id)&&(!saved.sha||/^[a-f0-9]{40}$/.test(saved.sha))){active=saved;refresh()}
 }catch{}
}
