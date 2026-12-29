// Model support, independent of plan and workspace permissions.
// https://learn.chatgpt.com/docs/pricing#speed-multipliers
const ultrafast = ['gpt-6.2-astra', 'gpt-6.2-sol', 'gpt-6-astra', 'gpt-6.1-sol']
const fast = [...ultrafast, 'gpt-6.3-astra', 'gpt-6.1-terra', 'gpt-6-sol', 'gpt-6-luna']
const modes = {
  fast: { name: 'Fast', tier: 'priority', models: fast },
  ultrafast: { name: 'Ultrafast', tier: 'ultrafast', models: ultrafast },
}
const argumentHint = '[on|off|status]'

// Claude includes its context window suffix in the picker, but strips it on send.
function modelId(model) {
  return model.replace(/\[(?:1m|200k)\]$/i, '')
}

function reply(text, exitCode = 0) {
  return { text, isTextDisplayOnly: true, exitCode }
}

export function register(on) {
  // This module lives inside the Claude process. Nothing is written to the
  // account's shared gateway or the user's settings.
  let selected

  on('session.start', async ($, event, next) => {
    await $.command.register({
      name: 'ultrafast', description: 'Toggle OpenAI Ultrafast speed for this session',
      argumentHint, immediate: true,
    })
    return next(event)
  })

  // /fast already exists in Claude Code. Handle it locally so it cannot
  // switch the model to Opus or change the Anthropic fastMode preference.
  on('command.describe', { command: 'fast' }, ($, event, next) =>
    next({ ...event, description: 'Toggle OpenAI Fast speed for this session', argumentHint, isHidden: false }))

  for (const command of ['fast', 'ultrafast']) {
    on('command.run', { command }, async ($, event) => {
      const action = event.args.trim().toLowerCase()
      const model = modelId(await $.session.model())
      const session = await $.session.id()
      if (selected && (selected.session !== session || selected.model !== model)) {
        selected = undefined
        $.ui.invalidate('ui.render')
      }
      const current = selected?.name ?? 'Standard'
      if (action === 'status') return reply(`${current} · ${model}`)
      if (!['', 'on', 'off'].includes(action)) return reply(`Use /${command} ${argumentHint}`, 1)

      const mode = modes[command]
      if (action === 'off' || (!action && current === mode.name)) {
        selected = undefined
        $.ui.invalidate('ui.render')
        return reply(`Standard · ${model}`)
      }
      if (!mode.models.includes(model)) {
        return reply(`${mode.name} is unavailable for ${model}. Still on ${current}. Try /model gpt-6.2-astra or /model gpt-6.2-sol.`, 1)
      }
      selected = { session, model, name: mode.name, tier: mode.tier }
      $.ui.invalidate('ui.render')
      return reply(`${mode.name} selected · ${model} · May use more credits. Repeat /${command} for Standard.`)
    }).catch(() => reply('Could not set GPT speed. Check /fast status.', 1))
  }

  on('ui.render', { component: 'PromptHint' }, ($, event, next) => {
    if (!selected) return next(event)
    const tail = [event.props.tail, `⚡ ${selected.name}`].filter(Boolean).join(' · ')
    return next({ ...event, props: { ...event.props, tail } })
  })

  on('classic.PostModelSwitch', ($, event, next) => {
    if (selected && modelId(event.to_model) !== selected.model) {
      selected = undefined
      $.ui.invalidate('ui.render')
      $.ui.toast('Model changed. GPT speed is back to Standard.')
    }
    return next(event)
  })
  on('session.end', ($, event, next) => {
    // /clear and /resume can reuse the same process.
    selected = undefined
    $.ui.invalidate('ui.render')
    return next(event)
  })

  // The engine supplies the uncompressed body and retains the response
  // stream. Leave background calls on other models and other plugins alone.
  on('http.fetch', async ($, event, next) => {
    const { init, url } = event
    if (!selected || next.origin.plugin !== 'engine' ||
        init?.method !== 'POST' || typeof init.body !== 'string') return next(event)
    const gateway = await $.env.get('ANTHROPIC_BASE_URL')
    if (!/^http:\/\/127\.0\.0\.1:\d+$/.test(gateway) ||
        url.split('?')[0] !== `${gateway}/v1/messages`) return next(event)
    const session = await $.session.id()
    if (selected?.session !== session) return next(event)
    let body
    try { body = JSON.parse(init.body) } catch { return next(event) }
    if (body?.model !== selected.model) return next(event)
    // CLIProxyAPI gives Anthropic's speed=fast precedence over service_tier.
    if (body.speed === 'fast') delete body.speed
    body.service_tier = selected.tier
    return next({ ...event, init: { ...init, body: JSON.stringify(body) } })
  })
}
