const catalog = {
  Codex: ['GPT-6.1 Terra', 'GPT-6.2 Sol', 'GPT-6.3 Astra'],
  Claude: ['Claude Haiku 5.5', 'Claude Sonnet 5.5', 'Claude Opus 5.5']
}

export function recommend(agent, task, budget, remaining) {
  const available = Object.keys(catalog).filter(name => remaining[name] !== 0)
  const fixed = Object.hasOwn(catalog, agent)
  const ranked = available.sort((a,b) => (remaining[b] ?? 0) - (remaining[a] ?? 0))
  const primary = fixed ? agent : ranked[0] || 'Codex'
  const low = remaining[primary] != null && remaining[primary] <= 15
  const level = budget === 2 ? 2 : task === 0 || low && budget === 0 ? 0 : task === 2 && budget === 1 ? 2 : 1
  const model = catalog[primary][level]
  const reason = level === 0 ? 'Revisión breve de piezas y errores.' :
    level === 1 ? 'Equilibrio entre consumo y revisión de geometría, materiales y R15.' :
    'Análisis profundo de cabina, mecánica y dependencias entre piezas.'
  return {primary, model, reason, ranked}
}

export function setupModels(canExport) {
  const field = name => document.getElementById('ds' + name)
  const pick = field('Model')
  function update() {
    const agent = field('Agent').value
    const remaining = {}
    for (const name of Object.keys(catalog)) {
      const input = field(name)
      remaining[name] = input.value && input.validity.valid ? Number(input.value) : null
    }
    const advice = recommend(agent, field('Task').selectedIndex, field('Budget').selectedIndex, remaining)
    const previous = pick.value
    pick.replaceChildren(new Option('Automático · ' + advice.model, 'auto'))
    const providers = Object.hasOwn(catalog, agent) ? [agent] : Object.keys(catalog)
    for (const provider of providers) {
      for (const model of catalog[provider]) {
        pick.add(new Option(model + (model === advice.model ? ' · recomendado' : ''), model))
      }
    }
    pick.value = [...pick.options].some(o => o.value === previous) ? previous : 'auto'
    const model = pick.value === 'auto' ? advice.model : pick.value
    const primary = providers.find(name => catalog[name].includes(model))
    const secondary = agent === 'both' && advice.ranked.find(name => name !== primary)
    const blocked = remaining[primary] === 0
    const extra = secondary ? ' Si hay fallos, segunda revisión con ' + catalog[secondary][1] + '.' : ''
    field('Advice').textContent = blocked ? 'Saldo indicado agotado. Actualiza los porcentajes o cambia de agente.' :
      'Recomendado · ' + advice.model + '. ' + advice.reason + extra
    field('Brief').disabled = blocked || !canExport()
    return {agent:primary, model, taskType:field('Task').value,
      secondReview:secondary ? {agent:secondary,model:catalog[secondary][1],onlyOnFailure:true} : null}
  }
  for (const name of ['Agent','Budget','Task','Model','Codex','Claude']) {
    field(name).addEventListener('input', update)
    field(name).addEventListener('change', update)
  }
  update()
  return update
}
