"use strict";
(() => {
  const {Pool, modelNames, terms, words, norm, routeSkill} = CoreModels;
  const unknown = "Я пока этого не знаю.";
  const numberWords = ["", "перв", "втор", "трет", "четвер", "пят"];
  const epoch = () => Date.now() / 1000;
  const clone = value => JSON.parse(JSON.stringify(value));
  const fail = message => { throw new Error(message); };
  const open = /^открой\s+(?:ссылку\s+)?[«\["<]?(https?:\/\/[^\s»\]"<>]+)[»\]">]?(?:\s+и\s+найди,?\s+(?:что\s+на\s+странице\s+сказано\s+про\s+|про\s+)?(.+))?$/i;
  const complex = /титр|субтитр|таймкод|\b(?:srt|vtt|csv|webvtt)\b|сценар|сюжет|инструкц|памятк|шаг|материал|файл|документ|(?:напиши|собери|создай) сцен/i;
  const timestamp = "(\\d{2}:\\d{2}:\\d{2}[,.]\\d{3})";
  const lineCue = new RegExp("^" + timestamp + "\\s*(?:-->|→)\\s*" + timestamp + "\\s*(?:\\|\\s*)?(.+)$");
  const parser = /^(\d+)\n(\d{2}:\d{2}:\d{2},\d{3}) --> (\d{2}:\d{2}:\d{2},\d{3})\n([^]+)$/;
  const programSRT = `function render(cues) {
    function stamp(ms) {
      const parts = [Math.floor(ms / 3600000), Math.floor(ms / 60000) % 60, Math.floor(ms / 1000) % 60];
      return parts.map(n => String(n).padStart(2, "0")).join(":") + "," + String(ms % 1000).padStart(3, "0");
    }
    return cues.map(([a,b,text], index) => (index + 1) + "\\n" + stamp(a) + " --> " + stamp(b) + "\\n" + text + "\\n\\n").join("");
  }`;

  function parseStamp(value) {
    const [h, m, s, ms] = value.split(/[:.,]/).map(Number);
    if (m >= 60 || s >= 60) fail("Минуты и секунды в таймкоде должны быть меньше 60.");
    return ((h * 60 + m) * 60 + s) * 1000 + ms;
  }

  function sceneNumber(prompt) {
    const value = prompt.match(/сцен[а-яё]*\s*(?:номер\s*|№\s*)?(\d+)|(\d+)[- ]?(?:й|я|ой|ю)?\s+сцен/i);
    if (value) return Number(value[1] || value[2]);
    const word = prompt.toLowerCase().match(/([а-яё]+)\s+сцен/);
    const matching = numberWords.findIndex((prefix, index) => index && word?.[1].startsWith(prefix));
    return matching > 0 ? matching : null;
  }

  function splitScenes(body) {
    const list = [];
    let section = {number: null, lines: []};
    for (const line of body.split(/\r?\n/)) {
      const header = line.match(/^\s*#{0,6}\s*сцена\s*№?\s*(\d+)(?:\D|$)/i);
      if (header) {
        if (section.lines.length) list.push(section);
        section = {number: Number(header[1]), lines: []};
      } else if (line.trim()) section.lines.push(line.trim());
    }
    if (section.lines.length) list.push(section);
    return list;
  }

  function wrap(text, limit, maxLines, removeFillers) {
    if (removeFillers) {
      text = text.replace(/(^|:\s+)(?:ну,\s*|в общем,\s*|как бы\s*)+/gi, "$1");
      text = text.replace(/:\s*([а-яё])/i, (_, first) => ": " + first.toUpperCase());
    }
    const result = [];
    let line = "";
    for (const word of text.split(/\s+/)) {
      if (!word) continue;
      if (line && line.length + 1 + word.length > limit) {
        result.push(line);
        line = "";
      }
      if (line) line += " ";
      line += word;
      while (line.length > limit) {
        result.push(line.slice(0, limit));
        line = line.slice(limit);
      }
    }
    if (line) result.push(line);
    if (result.length > maxLines) {
      result.length = maxLines;
      result[maxLines - 1] = result[maxLines - 1].slice(0, limit - 1).trimEnd() + "…";
    }
    return result.join("\n");
  }

  function cueSheet(lines, rule, remove) {
    const limit = Math.min(90, Math.max(8, Number(rule.match(/(\d+)\s*(?:знаков|символов)\s+в строке/i)?.[1] || 42)));
    const maxLines = Math.min(4, Math.max(1, Number(rule.match(/(\d+)\s*строк[а-яё]*\s+на/i)?.[1] || 2)));
    let last = 0, guessed = false;
    const cues = lines.map(line => {
      const match = line.match(lineCue);
      const text = match?.[3] || line;
      const start = match ? parseStamp(match[1]) : last;
      const end = match ? parseStamp(match[2]) : start + Math.max(1800, Math.min(5000, text.length * 70));
      if (start < last || end <= start) fail("Таймкоды сцены пересекаются или идут в обратном порядке.");
      last = end;
      guessed ||= !match;
      return [start, end, wrap(text, limit, maxLines, remove && /паразит/i.test(rule))];
    });
    return {cues, guessed, limit, maxLines};
  }

  function verifySRT(text, sheet) {
    const cues = text.trim().split("\n\n").map((value, index) => {
      const fields = value.match(parser);
      if (!fields || Number(fields[1]) !== index + 1) fail("Экспортёр вернул повреждённую дорожку.");
      const lines = fields[4].split("\n");
      if (lines.length > sheet.maxLines || lines.some(line => line.length > sheet.limit)) fail("Нарушено ограничение строк.");
      return [parseStamp(fields[2]), parseStamp(fields[3]), fields[4]];
    });
    if (JSON.stringify(cues) !== JSON.stringify(sheet.cues)) fail("Экспортёр изменил интервалы или текст.");
  }

  function overlap(topic, paragraph) {
    const base = terms(paragraph);
    return terms(topic).filter(term => base.includes(term) || (term.length >= 4 &&
      base.some(word => word.startsWith(term.slice(0, 4))))).length;
  }

  class Runtime {
    constructor(adapter) {
      this.adapter = adapter;
      this.storage = Promise.resolve();
      this.current = new Set();
    }

    async start() {
      this.state = await this.adapter.state();
      if (!this.state) {
        this.state = {
          schema: 1, seq: 5, projects: [
            {id: 1, name: "Курьер", rule: "Титры SRT. Максимум 36 знаков в строке, до 2 строк на реплику. Убрать слова-паразиты.",
              files: [{id: 5, name: "Курьер.md", body: await this.adapter.seed()}]},
            {id: 2, name: "Заметки", rule: "", files: []}
          ], chats: [{id: 3, project: 1, name: "Новый чат", messages: [], job: null},
            {id: 4, project: 2, name: "Новый чат", messages: [], job: null}],
          settings: {tint: .87, color: "#150d22", image: ""}, lessons: [], versions: [], active: {},
        };
      }
      if (this.state.schema !== 1) fail("Формат сохранённого проекта не поддерживается.");
      let interrupted = false;
      for (const chat of this.state.chats) {
        if (chat.job?.state === "running") {
          Object.assign(chat.job, {state: "failed", ended: epoch(), stage: chat.job.stage + " · приложение закрыто"});
          interrupted = true;
        }
      }
      if (interrupted || !this.state.initialized) {
        this.state.initialized = true;
        await this.save();
      }
      this.models = new Pool(this.adapter.load, this.state);
      await this.models.ready();
      return true;
    }

    save() {
      const snapshot = JSON.stringify(this.state);
      const previous = this.storage;
      const next = previous.catch(() => {}).then(() => this.adapter.save(snapshot));
      this.storage = next;
      return next;
    }

    id() { return ++this.state.seq; }
    project(id) { return this.state.projects.find(item => item.id === id) || fail("Проект не найден."); }
    chat(id) { return this.state.chats.find(item => item.id === id) || fail("Чат не найден."); }

    async api(path, data) {
      const [type, id, action] = path.split("/");
      const key = Number(id);
      const input = data || {};
      if (type === "index") return clone({projects: this.state.projects.map(({files, ...p}) => p),
        chats: this.state.chats.map(({messages, job, ...c}) => c), settings: this.state.settings, selected: this.state.selected, ready: true});
      if (type === "selection") {
        this.state.selected = this.chat(input.chat).id;
    } else if (type === "settings") {
        this.state.settings = clone(input);
      } else if (type === "project" && !id) {
        const project = {id: this.id(), name: input.name.trim(), rule: "", files: []};
        if (!project.name) fail("Укажи название.");
        this.state.projects.push(project);
        return this.newChat(project, true);
      } else if (type === "project") {
        const project = this.project(key);
        if (!action) return clone({...project, versions: this.state.versions.filter(item => item.project === key)
          .map(({weights, ...version}) => version), active: Object.fromEntries(modelNames.map(name =>
            [name, this.state.active[key + ":" + name] || 0]))});
        if (action === "chat") return this.newChat(project);
        if (action === "rule") project.rule = input.rule;
        if (action === "file") {
          const existing = project.files.find(item => item.name === input.name);
          if (existing) existing.body = input.body;
          else project.files.push({id: this.id(), name: input.name, body: input.body});
        }
        if (action === "lesson") {
          if (!modelNames.includes(input.model)) fail("Выбери модель.");
          const lesson = {...input, project: key, id: this.id()};
          this.state.lessons.push(lesson);
          await this.save();
          return {lesson: lesson.id};
        }
        if (action === "train") return this.train(key, input.model);
        if (action === "rollback") {
          if (input.version && !this.state.versions.some(v => v.id === input.version &&
            v.project === key && v.model === input.model)) fail("Версия относится к другой модели.");
          this.state.active[key + ":" + input.model] = input.version;
        }
      } else if (type === "chat") {
        const chat = this.chat(key);
        if (!action) return clone({...chat, now: epoch()});
        if (action === "send") return this.send(chat, input.text, input.mode);
      } else if (type === "job" && action === "cancel") {
        const chat = this.state.chats.find(item => item.job?.id === key);
        if (!chat || chat.job.state !== "running") return {cancelled: false};
        Object.assign(chat.job, {state: "cancelled", ended: epoch()});
        this.adapter.cancel?.(key);
        await this.save();
        return {cancelled: true};
      } else fail("Команда не найдена.");
      await this.save();
      return {ok: true};
    }

    async newChat(project, includeProject = false) {
      const chat = {id: this.id(), name: "Новый чат", project: project.id, messages: [], job: null};
      this.state.chats.unshift(chat);
      await this.save();
      return includeProject ? {project: project.id, chat: chat.id} : {chat: chat.id};
    }

    async send(chat, value, mode = "auto") {
      const text = value.trim();
      if (!text) fail("Напиши сообщение.");
      if (chat.job?.state === "running") fail("В этом чате уже идёт работа.");
      if (this.current.size >= 1) fail("Дождись завершения задачи или отмени её.");
      const job = {id: this.id(), state: "running", stage: "Принимает задачу", started: epoch(), ended: null,
        events: [], mode};
      job.events.push([job.started, job.stage]);
      chat.job = job;
      chat.messages.push({id: this.id(), role: "user", text, meta: {}});
      if (chat.name === "Новый чат") chat.name = text.replace(/\s+/g, " ").slice(0, 48);
      this.current.add(job.id);
      try { await this.save(); } catch (error) { this.current.delete(job.id); job.state = "failed"; throw error; }
      setTimeout(() => this.run(chat, job, text, mode), 0);
      return {job: job.id};
    }

    async run(chat, job, text, mode) {
      const check = () => { if (job.state !== "running") fail("Запрос отменён."); };
      const stage = async name => {
        check();
        if (name !== job.stage) {
          job.stage = name;
          job.events.push([epoch(), name]);
          await this.save();
        }
      };
      try {
        const result = await this.route(this.project(chat.project), text, chat.messages, stage, check, job.id, mode);
        check();
        chat.messages.push({id: this.id(), role: "assistant", text: result.text, meta: result.meta});
        job.state = result.meta.notice ? "failed" : "done";
        job.ended = epoch();
        await this.save();
      } catch (error) {
        if (job.state === "running") {
          job.state = "failed";
          job.ended = epoch();
          chat.messages.push({id: this.id(), role: "assistant", text: error.message, meta: {notice: true}});
          await this.save();
        }
      } finally {
        this.current.delete(job.id);
      }
    }

    async prediction(project, name, prompt, skill = "qa") {
      return (await this.models.model(project.id, name)).predict(prompt, skill);
    }

    async route(project, prompt, history, stage, check, job, mode) {
      const browser = prompt.match(open);
      if (browser) return this.browse(project, browser[1], browser[2]?.replace(/[«»"?.!]$/g, "").trim() || "", stage, check, job);
      const response = (text, meta = {}) => ({text, meta: {owner: "text", ...meta}});
      if (complex.test(prompt)) {
        await stage("Определяет план");
        const plan = await this.prediction(project, "architect", prompt);
        const hasScene = /сцен[а-яё]*/i.test(prompt);
        if (plan?.topic === "subtitle") return this.subtitles(project, prompt, mode, stage, check);
        if (plan || (hasScene && /(?:напиши|создай|собери) сцен/i.test(prompt))) {
          return this.compose(project, prompt, plan?.topic || "scenario", stage);
        }
        if (/^найди\b|^найди /i.test(prompt)) {
          await stage("Ищет в материалах");
          const topic = prompt.split(/\sпро\s/i).at(-1);
          const candidates = project.files.flatMap(file => file.body.split(/\n/).map(text => ({text, title: file.name})));
          const quote = await this.quote(project, topic, candidates);
          return {text: quote?.text || "Подходящий фрагмент не найден.", meta: {owner: "materials",
            source: quote ? {title: quote.title} : undefined, task: topic}};
        }
      }
      await stage("Подбирает ответ");
      const edit = await this.prediction(project, "text", prompt, "edit");
      const previous = [...history].reverse().find(item => item.role === "assistant" && item.meta.owner === "text" && item.meta.topic);
      if (edit || /^покажи .*пример/i.test(prompt)) {
        if (!previous) return response("Какой ответ нужно упростить или дополнить?");
        const {meta, text} = previous;
        if (/пицц/i.test(prompt) && meta.pizza) return response(meta.pizza, meta);
        const short = meta.short || text.split(/(?<=[.!?])\s/)[0];
        return response(edit?.topic === "short" ? short : meta.example || short, meta);
      }
      const model = await this.prediction(project, "text", prompt, routeSkill(prompt));
      if (!model) return response(unknown);
      const meta = {topic: model.topic, task: prompt, short: model.short, example: model.example, pizza: model.examples?.pizza};
      if (model.learned || model.text) return response(model.learned || model.text, meta);
      if (/отвечай кратко|одним предложением/i.test(project.rule)) return response(model.short, meta);
      const parts = [model.explanation, "Пример. " + model.example];
      if (/сначала (?:давай )?пример/i.test(project.rule)) parts.reverse();
      return response(parts.join("\n\n"), meta);
    }

    async quote(project, topic, candidates) {
      if (!topic) return candidates.find(item => item.text.length >= 35) || candidates[0];
      const ranked = candidates.map(item => ({...item, matches: overlap(topic, item.text),
        exact: (" " + norm(item.text) + " ").includes(" " + norm(topic) + " ")}))
        .filter(item => item.matches || item.exact)
        .sort((a, b) => Number(b.exact) - Number(a.exact) || b.matches - a.matches || b.text.length - a.text.length);
      for (const item of ranked.slice(0, 20)) {
        const input = item.exact ? "цитата точная фраза совпадает источник" : item.matches > 1
          ? "цитата несколько слов совпадают основной абзац" : "абзац слово совпадает основной текст";
        if ((await this.prediction(project, "materials", input))?.topic === "pick") return item;
      }
      return null;
    }

    async browse(project, url, topic, stage, check, job) {
      await stage("Читает страницу");
      const page = await this.adapter.browse(url, topic, job);
      check();
      if (page.status) return {text: page.status, meta: {owner: "materials", notice: true,
        source: {title: page.title, url: page.url || url}}};
      await stage("Выбирает фрагмент");
      const quote = await this.quote(project, topic, page.paragraphs.map(text => ({text})));
      return {text: quote?.text?.slice(0, 850) || "В видимом тексте не найден фрагмент по этой теме.",
        meta: {owner: "materials", task: topic, source: {title: page.title, url: page.url || url}}};
    }

    async subtitles(project, prompt, mode, stage, check) {
      const number = sceneNumber(prompt);
      if (!number) return {text: "Укажи номер сцены, например «для второй сцены».", meta: {owner: "architect"}};
      const requiresEditing = /паразит/i.test(project.rule) && project.files.some(file =>
        splitScenes(file.body).some(scene => scene.number === number && scene.lines.some(
          line => /(?:^|:\s+)(?:ну,|в общем,|как бы\s)/i.test(line.match(lineCue)?.[3] || line))));
      const selected = mode === "auto" ? (requiresEditing ? "serial" : "solo") : mode;
      const collect = async () => {
        const candidates = [];
        const net = selected === "solo" ? null : await this.models.model(project.id, "materials");
        for (const file of project.files) for (const scene of splitScenes(file.body)) {
          const same = scene.number === number;
          const result = net?.predict(same ? "сцена номер совпадает раздел сценария" : "сцена номер другой раздел сценария");
          if (same && (!net || result?.topic === "pick")) candidates.push({...scene, title: file.name});
        }
        if (candidates.length !== 1) fail(candidates.length ? "Номер сцены встречается в нескольких файлах." : "Сцена не найдена.");
        return candidates[0];
      };
      const prepare = async () => {
        if (selected !== "solo" && (await this.prediction(project, "code", "Подготовь экспорт субтитров SRT SubRip"))?.topic !== "srt") {
          fail("Модель не подтвердила формат SRT.");
        }
        return programSRT;
      };
      let scene, program;
      if (selected === "parallel") {
        await stage("Выполняет 2 подзадачи");
        [scene, program] = await Promise.all([collect(), prepare()]);
      } else {
        await stage("Ищет сцену");
        scene = await collect();
        await stage("Пишет код");
        program = await prepare();
      }
      check();
      await stage("Сокращает реплики");
      let edit = false;
      if (selected !== "solo") {
        edit = (await this.prediction(project, "executor", "Отредактируй реплики для субтитров"))?.topic === "cue_edit";
        if (!edit) fail("Исполнитель не подтвердил обработку реплик.");
      }
      const sheet = cueSheet(scene.lines, project.rule, edit);
      await stage("Запускает экспортёр");
      const result = await this.adapter.export(program, sheet.cues);
      await stage("Проверяет результат");
      verifySRT(result, sheet);
      const timing = sheet.guessed ? "Таймкоды предложены для реплик без исходного времени." : "Таймкоды взяты из сцены.";
      const preview = sheet.cues.slice(0, 3).map(([,, text]) => text).join("\n\n");
      return {text: "Титры для сцены " + number + " готовы. " + timing + "\n\n" + preview, meta: {
        owner: "architect", task: prompt, topic: "subtitle", mode: selected, guessed: sheet.guessed,
        source: {title: scene.title}, file: {name: "scene-" + number + ".srt", body: result},
      }};
    }

    async compose(project, prompt, kind, stage) {
      const points = project.files.flatMap(file => file.body.split(/\n/).filter(line => line.trim() && !line.startsWith("#"))
        .map(line => ({line: line.match(lineCue)?.[3] || line, title: file.name})));
      if (!points.length) return {text: "Добавь текстовый материал в проект.", meta: {owner: "executor"}};
      await stage("Собирает сцену");
      const fallback = kind === "steps" ? "Преврати заметки в пошаговую инструкцию" : "Собери сценарий из материалов";
      const match = await this.prediction(project, "executor", prompt);
      const choice = match?.topic === kind ? match : await this.prediction(project, "executor", fallback);
      if (!choice) fail("Не удалось подобрать операцию для материалов.");
      const firstAction = /начинай сцену с действия/i.test(project.rule);
      const scene = [...points];
      if (firstAction) {
        const index = scene.findIndex(item => !/^[А-Яа-яЁё]+:\s/.test(item.line));
        if (index > 0) scene.unshift(...scene.splice(index, 1));
      }
      const selected = scene.length > 3 ? [scene[0], scene[Math.floor(scene.length / 2)], scene.at(-1)] : scene;
      const text = choice.learned || (kind === "steps" ? points.slice(0, 10).map((p, i) => (i + 1) + ". " + p.line).join("\n")
        : selected.map((p, i) => i === 0 && firstAction ? p.line : ["Начало", "Поворот", "Финал"][i] + ". " + p.line).join("\n\n"));
      await stage("Проверяет результат");
      return {text, meta: {owner: "executor", topic: kind, task: prompt,
        source: {title: [...new Set(points.map(p => p.title))].join(", ")}}};
    }

    async train(project, name) {
      const lessons = this.state.lessons.filter(item => item.project === project && item.model === name);
      if (!lessons.length) fail("Сначала запиши урок для этой модели.");
      const source = await this.models.model(project, name);
      const {out, bias, custom} = {out: Array.from(source.w2), bias: Array.from(source.b2), custom: {...source.custom}};
      let result;
      try { result = source.train(lessons); }
      finally { source.w2.set(out); source.b2.set(bias); source.custom = custom; }
      if (!result.accepted) return result;
      const version = this.id();
      this.state.versions.push({id: version, project, model: name, weights: result.weights});
      this.state.active[project + ":" + name] = version;
      await this.save();
      const {weights, ...stats} = result;
      return {...stats, version};
    }
  }

  globalThis.CoreRuntime = {Runtime, verifySRT};
})();
