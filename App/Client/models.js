"use strict";
(() => {
  const ignored = new Set(("а без бы в во где да для до если же за и из или как какой какая какие когда кто ли " +
    "мне можно можешь мой на надо не но о об от по под при про с со то у что чтобы чем " +
    "чему почему зачем отчего это объясни объяснить рассказать расскажи пожалуйста просто словами " +
    "называют называется такое значит означает работает работать нужно нужны нужен найти сделать " +
    "посчитать можно сколько находится правильно мой моя мои напиши сочини придумай составь сделай").split(" "));
  const words = text => text.toLowerCase().replaceAll("ё", "е").match(/[\p{L}\p{N}]+/gu) || [];
  const terms = text => [...new Set(words(text).filter(word => !ignored.has(word)))];
  const norm = text => words(text).join(" ");
  const modelNames = ["text", "materials", "code", "executor", "architect"];
  const routeSkill = prompt => /^(напиши|сочини|составь|придумай)\s+(?!пример|как)/i.test(prompt) ? "text" : "qa";

  function sparse(prompt, vocabulary) {
    const values = new Map();
    const put = (key, value) => {
      if (Object.hasOwn(vocabulary, key)) values.set(vocabulary[key], value);
    };
    for (const term of terms(prompt)) {
      put("word:" + term, 1.6);
      if (term.length >= 4) put("prefix:" + term.slice(0, 4), 1.4);
      const marked = "^" + term + "$";
      for (const n of [3, 4]) {
        for (let i = 0; i + n <= marked.length; i++) put("char:" + marked.slice(i, i + n), 1);
      }
    }
    const length = Math.hypot(...values.values());
    return new Map([...values].map(([index, value]) => [index, value / length]));
  }

  class Net {
    constructor(name, meta, bytes, delta = null) {
      this.name = name;
      this.meta = meta;
      this.width = meta.width;
      this.labels = meta.labels;
      this.n = this.labels.length;
      this.vocabulary = meta.vocabulary;
      const inputCount = Object.keys(meta.vocabulary).length * this.width;
      const data = new Float32Array(bytes);
      if (meta.schema !== 1 || data.length !== inputCount + this.width + this.width * this.n + this.n) {
        throw new Error("Несовместимые веса: " + name);
      }
      this.w1 = data.subarray(0, inputCount);
      this.b1 = data.subarray(inputCount, inputCount + this.width);
      this.w2 = delta ? Float32Array.from(delta.out) : data.slice(inputCount + this.width, data.length - this.n);
      this.b2 = delta ? Float32Array.from(delta.bias) : data.slice(data.length - this.n);
      this.custom = {...delta?.custom};
      this.responses = meta.responses;
      this.support = meta.support;
      this.bytes = data.byteLength;
    }

    hidden(vector) {
      const hidden = Float64Array.from(this.b1);
      for (const [index, value] of vector) {
        for (let j = 0; j < this.width; j++) hidden[j] += value * this.w1[index * this.width + j];
      }
      return hidden.map(Math.tanh);
    }

    logits(hidden) {
      const scores = Float64Array.from(this.b2);
      for (let j = 0; j < this.width; j++) {
        for (let k = 0; k < this.n; k++) scores[k] += hidden[j] * this.w2[j * this.n + k];
      }
      return scores;
    }

    predict(text, skill = "qa") {
      const vector = sparse(text, this.vocabulary);
      if (!vector.size) return null;
      const logits = this.logits(this.hidden(vector));
      const options = this.labels.map((label, index) => [label, index])
        .filter(([label]) => this.responses[label].skill === skill);
      if (!options.length) return null;
      options.sort((a, b) => logits[b[1]] - logits[a[1]]);
      const [label, index] = options[0];
      const confidence = 1 / options.reduce((sum, option) => sum + Math.exp(logits[option[1]] - logits[index]), 0);
      if (confidence < .58) return null;
      const anchor = this.responses[label].anchors;
      const tokens = terms(text);
      const hits = tokens.filter(word => anchor.includes(word) || (word.length >= 4 && anchor.includes("^" + word.slice(0, 4))));
      if (!hits.length || (this.name === "text" && hits.length / tokens.length < .2)) return null;
      let similarity = 0;
      for (const [id, indexes, values] of this.support) {
        if (id !== index) continue;
        let score = 0;
        for (let i = 0; i < indexes.length; i++) score += (vector.get(indexes[i]) || 0) * values[i];
        similarity = Math.max(similarity, score);
      }
      return similarity >= .24 ? {...this.responses[label], label, confidence, learned: this.custom[label]} : null;
    }

    train(lessons) {
      const old = {out: Array.from(this.w2), bias: Array.from(this.b2), custom: {...this.custom}};
      const replay = this.support.map(([label, i, v]) => [label, this.hidden(new Map(i.map((key, n) => [key, v[n]])))]);
      const opts = [];
      for (const lesson of lessons) {
        const skill = this.name === "text" ? routeSkill(lesson.task) : "qa";
        const text = [lesson.task, lesson.material].filter(Boolean).join(" ");
        const label = ["text", "executor"].includes(this.name) ? (lesson.target || this.predict(text, skill)?.label)
          : lesson.desired.trim().toLowerCase();
        const index = this.labels.indexOf(label);
        if (index < 0 || this.responses[label].skill !== skill) {
          throw new Error("Укажи поддерживаемую тему или метку: " + this.labels.filter(key => this.responses[key].skill === skill).join(", "));
        }
        if (lesson.probe && norm(lesson.probe) === norm(lesson.task)) {
          throw new Error("Проверочная формулировка должна отличаться от учебной.");
        }
        if (["text", "executor"].includes(this.name)) this.custom[label] = lesson.desired;
        const vector = sparse(text, this.vocabulary);
        if (!vector.size) throw new Error("В задаче нет слов из словаря этой модели.");
        opts.push({index, label, skill, sample: text, probe: lesson.probe});
        for (let i = 0; i < 12; i++) replay.push([index, this.hidden(vector)]);
      }
      const rate = .025;
      for (let epoch = 0; epoch < 12; epoch++) {
        for (const [label, hidden] of replay) {
          const scores = this.logits(hidden);
          const max = Math.max(...scores);
          const exp = scores.map(score => Math.exp(score - max));
          const total = exp.reduce((x, y) => x + y, 0);
          for (let k = 0; k < this.n; k++) {
            const gradient = rate * (exp[k] / total - Number(k === label));
            this.b2[k] -= gradient;
            for (let j = 0; j < this.width; j++) this.w2[j * this.n + k] -= gradient * hidden[j];
          }
        }
      }
      const missing = opts.flatMap(({label, skill, sample, probe}) =>
        [sample, probe].filter(prompt => prompt && this.predict(prompt, skill)?.label !== label));
      const regressions = [];
      for (const [prompt, expected, baseline] of this.meta.validation) {
        if (expected !== baseline) continue;
        const skill = expected ? this.responses[expected].skill : routeSkill(prompt);
        if ((this.predict(prompt, skill)?.topic ?? null) !== expected) regressions.push(prompt);
      }
      if (missing.length || regressions.length) {
        this.w2.set(old.out);
        this.b2.set(old.bias);
        this.custom = old.custom;
        return {accepted: false, missed: missing, regressions};
      }
      return {accepted: true, weights: {out: Array.from(this.w2), bias: Array.from(this.b2), custom: this.custom},
        probes: opts.filter(item => item.probe).length, quality: this.meta.validation.filter(([_, a, b]) => a === b).length,
        total: this.meta.validation.length};
    }
  }

  class Pool {
    constructor(load, state, limit = 7 * 1024 * 1024) {
      this.load = load;
      this.state = state;
      this.limit = limit;
      this.cache = new Map();
      this.pending = new Map();
      this.peak = 0;
      this.loads = [];
    }
    async ready() {
      this.manifest = await this.load("manifest.json");
      if (this.manifest.schema !== 1 || modelNames.some(name => !this.manifest.models[name]?.parameters)) {
        throw new Error("В приложении отсутствует совместимый комплект моделей.");
      }
      await this.model(0, "text");
    }
    model(project, name) {
      const version = this.state.active[project + ":" + name] || 0;
      const key = name + ":" + version;
      if (this.cache.has(key)) {
        const current = this.cache.get(key);
        this.cache.delete(key);
        this.cache.set(key, current);
        return Promise.resolve(current);
      }
      if (!this.pending.has(key)) {
        this.pending.set(key, this.create(name, version, key).finally(() => this.pending.delete(key)));
      }
      return this.pending.get(key);
    }
    async create(name, version, key) {
      const start = performance.now();
      const [meta, binary] = await Promise.all([this.load(name + ".json"), this.load(name + ".f32")]);
      if (binary.byteLength !== this.manifest.models[name].parameters * 4) throw new Error("Повреждены веса " + name);
      const net = new Net(name, meta, binary, this.state.versions.find(entry => entry.id === version)?.weights);
      const size = () => [...this.cache.values()].reduce((sum, net) => sum + net.bytes, 0);
      while (this.cache.size && size() + net.bytes > this.limit) this.cache.delete(this.cache.keys().next().value);
      this.cache.set(key, net);
      this.peak = Math.max(this.peak, size());
      this.loads.push([name, performance.now() - start]);
      return net;
    }
  }

  globalThis.CoreModels = {Net, Pool, modelNames, norm, routeSkill, terms, words};
})();
