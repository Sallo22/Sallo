"use strict";

const assert = require("node:assert/strict");
const crypto = require("node:crypto");
const {readFile} = require("node:fs/promises");
const {join} = require("node:path");
const {runInNewContext} = require("node:vm");
const {setTimeout: pause} = require("node:timers/promises");
const root = join(__dirname, "../App/Client");
require(join(root, "models.js"));
require(join(root, "runtime.js"));

function setup(memory = null, browse = null) {
  const adapter = {
    state: async () => memory && JSON.parse(memory),
    save: async data => { memory = data; },
    seed: () => readFile(join(root, "fixtures/courier.txt"), "utf8"),
    load: async name => {
      const file = await readFile(join(root, "models", name));
      return name.endsWith(".f32") ? file.buffer.slice(file.byteOffset, file.byteOffset + file.byteLength) : JSON.parse(file);
    },
    export: async (program, cues) => runInNewContext(program + "\nrender(cues)", {cues}, {timeout: 1000}),
    browse: browse || (async url => {
      await pause(240);
      return {title: "Оптика", url, paragraphs: ["Призма разлагает белый свет на спектр."]};
    }),
  };
  return {runtime: new CoreRuntime.Runtime(adapter), snapshot: () => memory};
}

async function ask(runtime, id, text, mode) {
  await runtime.api("chat/" + id + "/send", {text, mode});
  for (let i = 0; i < 300; i++) {
    const chat = await runtime.api("chat/" + id);
    if (chat.job.state !== "running") return {...chat, result: chat.messages.at(-1)};
    await pause(3);
  }
  throw new Error("Ответ не получен.");
}

async function tests() {
  const {runtime, snapshot} = setup();
  assert(await runtime.start());
  const manifest = runtime.models.manifest.models;
  for (const name of CoreModels.modelNames) {
    const model = await runtime.models.model(1, name);
    const weights = await readFile(join(root, "models", name + ".f32"));
    assert.equal(crypto.createHash("sha256").update(weights).digest("hex"), manifest[name].sha256);
    let wins = 0;
    for (const [query, expected, baseline] of model.meta.validation) {
      const skill = name !== "text" ? "qa" : expected ? model.responses[expected].skill : CoreModels.routeSkill(query);
      const answer = model.predict(query, skill)?.topic ?? null;
      assert.equal(answer, baseline, name + ": " + query);
      wins += Number(answer === expected);
    }
    assert.equal(wins, manifest[name].checks[0], name);
  }
  const fraction = await ask(runtime, 3, "Можешь объяснить, что называют дробью?");
  assert.match(fraction.result.text, /равных частей/);
  const simpler = await ask(runtime, 3, "Объясни это попроще, без терминов");
  assert.match(simpler.result.text, /В записи 3\/4/);
  const missing = await ask(runtime, 3, "Кто изобрёл кахон?");
  assert.match(missing.result.text, /не знаю/);
  const p = await runtime.api("project", {name: "Новый фильм"});
  await runtime.api("project/" + p.project + "/rule", {rule: "Начинай сцену с действия"});
  await runtime.api("project/" + p.project + "/file", {name: "Фрагмент.txt", body: "Курьер: Привет.\nОткрывается дверь.\nКурьер: Документы."});
  const other = await runtime.api("project/" + p.project + "/chat", {});
  assert.equal((await runtime.api("chat/" + other.chat)).messages.length, 0);
  const scene = await ask(runtime, other.chat, "Собери сценарий из материалов проекта");
  assert.match(scene.result.text, /^Открывается дверь\./);
  for (const mode of ["solo", "serial", "parallel"]) {
    const srt = await ask(runtime, 3, "Сделай титры для второй сцены «Курьера»", mode);
    assert.equal(srt.job.state, "done", srt.result.text);
    assert.equal(srt.result.meta.file.name, "scene-2.srt");
    assert.match(srt.result.meta.file.body, /00:00:04,000 --> 00:00:06,400/);
    assert.equal(srt.result.meta.file.body.includes("Ну, в общем"), mode === "solo");
  }
  const guess = await ask(runtime, 3, "Сделай субтитры для третьей сцены");
  assert(guess.result.meta.guessed);
  const site = await ask(runtime, 3, "Открой https://example.org и найди, что на странице сказано про призма");
  assert.match(site.result.text, /спектр/);
  assert.equal(site.result.meta.source.url, "https://example.org");
  assert.deepEqual(site.job.events.map(event => event[1]), ["Принимает задачу", "Читает страницу", "Выбирает фрагмент"]);
  assert(site.job.ended > site.job.started);
  const ticket = await runtime.api("chat/3/send", {text: "Открой https://example.org и найди про призма"});
  await pause(50);
  await runtime.api("job/" + ticket.job + "/cancel", {});
  const cancelled = await runtime.api("chat/3");
  assert.equal(cancelled.job.state, "cancelled");
  await pause(240);
  assert.equal((await runtime.api("chat/3")).messages.length, cancelled.messages.length);
  await runtime.api("project/1/lesson", {model: "text", task: "Что такое дробь?", target: "fraction",
    desired: "Дробь показывает долю целого.", probe: "Как понимать запись дробью?"});
  const training = await runtime.api("project/1/train", {model: "text"});
  assert(training.accepted, JSON.stringify(training));
  assert.equal(training.probes, 1);
  const before = await runtime.models.model(1, "text");
  assert.notDeepEqual(before.w2, (await runtime.models.model(0, "text")).w2);
  assert.match((await ask(runtime, 3, "Как понимать запись дробью?")).result.text, /^Дробь показывает долю/);
  await runtime.api("selection", {chat: other.chat});
  const reload = setup(snapshot()).runtime;
  await reload.start();
  assert.equal((await reload.api("index")).selected, other.chat);
  assert.equal((await reload.api("project/" + p.project)).rule, "Начинай сцену с действия");
  assert.match((await ask(reload, 3, "Как понимать запись дробью?")).result.text, /^Дробь показывает долю/);
  await reload.api("project/1/rollback", {model: "text", version: 0});
  assert.match((await ask(reload, 3, "Как понимать запись дробью?")).result.text, /равных частей/);
  console.log("Pass: 5 held-out model sets, clean start, text and context, project rule, export modes, quote, cancellation, persisted versions and rollback.");
}

async function benchmark(scene, mode) {
  const {runtime} = setup();
  await runtime.start();
  const maxRSSBase = process.resourceUsage().maxRSS;
  const times = [];
  let result;
  for (let i = 0; i < 2; i++) {
    const start = performance.now();
    result = await ask(runtime, 3, "Сделай титры для сцены номер " + scene + " «Курьера»", mode);
    times.push(performance.now() - start);
  }
  assert(result.result.meta.file, result.result.text);
  console.log(JSON.stringify({times, load: runtime.models.loads.slice(1).reduce((a, b) => a + b[1], 0),
    maxRSS: process.resourceUsage().maxRSS / 1024, maxRSSBase: maxRSSBase / 1024, weights: runtime.models.peak / 1024**2,
    quality: result.result.meta.file.body.includes("Ну, в общем") ? 3 : 4}));
}

(process.argv[2] === "bench" ? benchmark(Number(process.argv[3]), process.argv[4]) : tests())
  .catch(error => {console.error(error); process.exitCode = 1;});
