import assert from 'node:assert/strict'
import test from 'node:test'
import { register } from '../speed/hooks/register.mjs'

const gateway = 'http://127.0.0.1:8317'
const messages = gateway + '/v1/messages?beta=true'

// Exercise the mod through Claude Code's event API without an account or a network.
async function session(model, id = 'first') {
  const hooks = []
  register((name, match, run) => {
    hooks.push({ name, match: run ? match : {}, run: run ?? match })
    return { catch() {} }
  })
  const api = {
    session: { id: async () => id, model: async () => model },
    env: { get: async name => name === 'ANTHROPIC_BASE_URL' ? gateway : undefined },
    command: { register: async () => {} },
    ui: { invalidate() {}, toast() {} },
  }
  function emit(name, event, plugin = 'engine') {
    const hook = hooks.find(h => h.name === name &&
      Object.entries(h.match).every(([key, value]) => event[key] === value))
    const next = Object.assign(e => e, { origin: { plugin } })
    return hook ? hook.run(api, event, next) : next(event)
  }
  await emit('session.start', { isInteractive: true })
  return {
    command: (command, args = '') => emit('command.run', { command, args, origin: { kind: 'composer' } }),
    emit,
    async request({ url = messages, method = 'POST', plugin, target, extra } = {}) {
      const body = {
        model: target ?? model.replace(/\[1m\]$/, ''), stream: true, output_config: { effort: 'high' },
        messages: [{ role: 'user', content: 'hello' }],
      }
      const init = { method, body: JSON.stringify({ ...body, ...extra }) }
      const sent = await emit('http.fetch', { url, init }, plugin)
      const { service_tier, ...rest } = JSON.parse(sent.init.body)
      assert.deepEqual(rest, body)
      return service_tier
    },
  }
}

for (const model of ['gpt-6.2-astra[1m]', 'gpt-6.2-sol']) {
  test(`${model} switches tiers on the next request and toggles back to Standard`, async () => {
    const cli = await session(model)
    assert.equal(await cli.request(), undefined)
    await cli.command('fast')
    assert.equal(await cli.request(), 'priority')
    const result = await cli.command('ultrafast')
    assert.equal(result.isTextDisplayOnly, true)
    assert.equal(await cli.request(), 'ultrafast')
    assert.equal(await cli.request({ extra: { speed: 'fast' } }), 'ultrafast')
    await cli.command('ultrafast')
    assert.equal(await cli.request(), undefined)
  })
}

test('Fast-only models retain Fast on unsupported, invalid and status commands', async () => {
  for (const model of ['gpt-6.3-astra', 'gpt-6-luna']) {
    const cli = await session(model)
    await cli.command('fast', 'on')
    await cli.command('fast', 'on')
    assert.ok((await cli.command('ultrafast')).exitCode > 0)
    assert.match((await cli.command('fast', 'status')).text, /Fast/)
    assert.ok((await cli.command('fast', 'invalid')).exitCode > 0)
    assert.equal(await cli.request(), 'priority')
    await cli.command('fast', 'off')
    assert.equal(await cli.request(), undefined)
  }
})

test('speed is local to one session and resets on /clear', async () => {
  const a = await session('gpt-6.2-astra')
  const b = await session('gpt-6.2-astra', 'second')
  await a.command('ultrafast')
  assert.equal(await b.request(), undefined)
  await b.command('fast')
  assert.equal(await a.request(), 'ultrafast')
  await a.emit('session.end', { reason: 'clear' })
  assert.equal(await a.request(), undefined)
  assert.equal(await b.request(), 'priority')
})

test('unknown models stay on Standard', async () => {
  const cli = await session('gpt-6.2-astra-custom')
  for (const command of ['fast', 'ultrafast']) {
    assert.match((await cli.command(command)).text, /unavailable/)
    assert.equal(await cli.request(), undefined)
  }
})

test('the speed hint keeps other prompt text and disappears when toggled off', async () => {
  const cli = await session('gpt-6.2-astra')
  const hint = () => cli.emit('ui.render', { component: 'PromptHint', props: { tail: 'other' } }).props.tail
  assert.equal(hint(), 'other')
  await cli.command('fast')
  assert.match(hint(), /other .*Fast/)
  await cli.command('fast')
  assert.equal(hint(), 'other')
})

test('only the selected model on this gateway receives the tier', async () => {
  const cli = await session('gpt-6.2-sol')
  await cli.command('ultrafast')
  for (const other of [
    { url: 'http://127.0.0.1:8318/v1/messages' }, { url: gateway + '/v1/messages/count_tokens' },
    { plugin: 'other' }, { method: 'GET' }, { target: 'gpt-6.2-astra' }, { target: 'gpt-6-luna' },
  ]) assert.equal(await cli.request(other), undefined)
  assert.equal(await cli.request(), 'ultrafast')
  await cli.emit('classic.PostModelSwitch', { to_model: 'gpt-6.3-astra' })
  await cli.emit('classic.PostModelSwitch', { to_model: 'gpt-6.2-sol' })
  assert.equal(await cli.request(), undefined)
})
