"use strict";

const $ = id => document.getElementById(id);
const names = {text: "Текст", materials: "Материалы", code: "Код", executor: "Исполнитель", architect: "Архитектор"};
const state = {
  index: null, project: 0, chat: 0, active: null, offset: 0, mounted: new Set(), busy: false,
  sticky: true, switching: false, readiness: "Загружает модели",
};
const history = $("history");
const messages = $("messages");
const prompt = $("prompt");
const panel = $("panel");
const stage = $("status");

function el(tag, props = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(props)) {
    if (key === "text") node.textContent = value;
    else if (key === "class") node.className = value;
    else if (key === "click") node.addEventListener("click", value);
    else if (key === "value") node.value = value;
    else node.setAttribute(key, value);
  }
  node.append(...children);
  return node;
}

async function api(path, data) {
  if (!window.ladnostudio) throw new Error("Локальная среда приложения недоступна.");
  return window.ladnostudio.api(path, data);
}

function bottom(behavior = "instant") {
  history.scrollTo({top: history.scrollHeight, behavior});
  $("bottom").hidden = true;
}

function syncBottom() {
  if (state.sticky) requestAnimationFrame(() => { if (state.sticky) bottom(); });
}

function sizeInput() {
  prompt.style.height = "34px";
  prompt.style.height = Math.min(128, prompt.scrollHeight) + "px";
  $("send").disabled = !prompt.value.trim() || !state.chat || state.busy;
  syncBottom();
}

function status() {
  const job = state.active;
  if (state.readiness && !job) {
    stage.classList.add("active");
    if (stage.textContent !== state.readiness) stage.textContent = state.readiness;
    return;
  }
  const enabled = job && job.state !== "done";
  stage.classList.toggle("active", Boolean(enabled));
  stage.setAttribute("aria-hidden", enabled ? "false" : "true");
  stage.classList.toggle("error", job?.state === "failed");
  const running = job?.state === "running";
  $("stop").hidden = !running;
  $("send").hidden = running;
  if (enabled) {
    const elapsed = Math.max(0, Math.floor((job.ended || Date.now() / 1000 + state.offset) - job.started));
    const timer = [Math.floor(elapsed / 60), elapsed % 60].map(n => String(n).padStart(2, "0")).join(":");
    const label = job.state === "failed" ? "Ошибка · " + job.stage :
      job.state === "cancelled" ? "Отменено" : job.stage;
    const text = label + " · " + timer;
    if (stage.textContent !== text) stage.textContent = text;
  }
}

function appendMessage(message, animate) {
  const item = el("article", {class: "glass bubble " + message.role + (animate ? " enter" : "")});
  item.dataset.message = message.id;
  item.append(el("div", {class: "content", text: message.text}));
  const source = message.meta.source;
  if (source && (source.title || source.url)) {
    const title = source.title || source.url;
    if (/^https?:\/\//i.test(source.url || "")) {
      item.append(el("a", {class: "source", href: source.url, target: "_blank",
        rel: "noopener noreferrer", text: title}));
    } else {
      item.append(el("span", {class: "source", text: title}));
    }
  }
  if (message.meta.file) {
    const {body, name} = message.meta.file;
    const link = el("a", {class: "download", text: "Скачать " + name, download: name});
    link.href = "#";
    link.addEventListener("click", event => {
      event.preventDefault();
      run(() => window.ladnostudio.share({name, body}));
    });
    item.append(link);
  }
  messages.append(item);
}

async function refresh() {
  if (!state.chat || state.switching) return;
  const key = state.chat;
  const data = await api("chat/" + key);
  if (key !== state.chat || state.switching) return;
  showChat(data);
}

function showChat(data) {
  state.current = data;
  state.active = data.job;
  state.offset = data.now - Date.now() / 1000;
  for (const message of data.messages) {
    if (!state.mounted.has(message.id)) {
      appendMessage(message, state.mounted.size > 0);
      state.mounted.add(message.id);
    }
  }
  const project = state.index?.projects.find(p => p.id === state.project);
  const title = data.name === "Новый чат" ? project?.name || data.name : data.name;
  $("projectTitle").textContent = title;
  $("projectTitle").title = title;
  status();
  sizeInput();
}

async function selectChat(id) {
  state.switching = true;
  try {
    const data = await api("chat/" + id);
    state.chat = data.id;
    state.project = data.project;
    state.mounted.clear();
    messages.replaceChildren();
    state.sticky = true;
    state.active = null;
    await api("selection", {chat: state.chat});
    showChat(data);
    if (panel.open) panel.close();
  } finally {
    state.switching = false;
  }
}

async function loadIndex() {
  state.index = await api("index");
  renderSettings(state.index.settings);
  return state.index;
}

function renderSettings(settings) {
  const target = document.documentElement.style;
  target.setProperty("--tint", settings.tint);
  target.setProperty("--back-color", settings.color);
  target.setProperty("--back-image", settings.image ? 'url("' + settings.image + '")' : "none");
}

function open(title, ...nodes) {
  $("panelTitle").textContent = title;
  $("panelBody").replaceChildren(...nodes);
  if (!panel.open) panel.showModal();
}

const row = (label, click, detail = "", current = false) =>
  el("button", {type: "button", class: "row" + (current ? " current" : ""), click: () => run(click)},
    el("span", {text: label}), el("small", {text: detail}));
const group = (...rows) => el("div", {class: "group"}, ...rows);
const section = title => el("div", {class: "section-label", text: title});

async function projects() {
  const data = await loadIndex();
  const list = data.projects.map(p => {
    const count = data.chats.filter(c => c.project === p.id).length;
    return row(p.name, () => projectChats(p.id), count + " " + russianChats(count), p.id === state.project);
  });
  open("Проекты", group(...list), group(row("+ Новый проект", newProject)));
}

function russianChats(count) {
  if (count % 100 > 10 && count % 100 < 15) return "чатов";
  return count % 10 === 1 ? "чат" : count % 10 >= 2 && count % 10 <= 4 ? "чата" : "чатов";
}

async function projectChats(id) {
  const data = await loadIndex();
  const project = data.projects.find(p => p.id === id);
  const chats = data.chats.filter(c => c.project === id);
  open(project.name, group(row("+ Новый чат", () => newChat(id)),
    ...chats.map(c => row(c.name, () => selectChat(c.id), c.id === state.chat ? "Открыт" : "", c.id === state.chat))),
    group(row("Все проекты", projects)));
}

async function newChat(id) {
  const data = await api("project/" + id + "/chat", {});
  await loadIndex();
  await selectChat(data.chat);
}

function field(label, control) {
  return el("label", {class: "field"}, el("span", {text: label}), control);
}

function makeForm(title, fields, submitLabel, handler, extras = []) {
  const button = el("button", {class: "toolbar", type: "submit", text: submitLabel});
  const feedback = el("p", {class: "feedback", role: "status"});
  const form = el("form", {}, ...fields, button, feedback);
  form.addEventListener("submit", async event => {
    event.preventDefault();
    button.disabled = true;
    feedback.textContent = "";
    try {
      const message = await handler();
      if (message) feedback.textContent = message;
    } catch (error) {
      feedback.textContent = error.message;
    } finally {
      button.disabled = false;
    }
  });
  open(title, form, ...extras);
}

function newProject() {
  const name = el("input", {required: "", maxlength: "80"});
  makeForm("Новый проект", [field("Название", name)], "Создать", async () => {
    const created = await api("project", {name: name.value});
    await loadIndex();
    await selectChat(created.chat);
  });
}

function options() {
  open("Меню проекта", group(
    row("Чаты проекта", () => projectChats(state.project)),
    row("Новый чат", () => newChat(state.project)),
    row("Научить проект", teaching),
    row("Материалы", materials),
    row("Настройки", () => open("Настройки", group(row("Персонализация", personalization))))
  ));
}

function teaching() {
  open("Научить проект", group(
    row("Правило проекта", rule),
    row("Хороший пример", () => lesson(false)),
    row("Исправить ответ", () => lesson(true)),
    row("Дообучение и версии", versions)
  ));
}

async function rule() {
  const project = await api("project/" + state.project);
  const input = el("textarea", {rows: "4", maxlength: "1500", value: project.rule});
  makeForm("Правило проекта", [field("Правило", input),
    el("p", {class: "description", text: "Поддерживает «Начинай сцену с действия», порядок учебного ответа и правила строк SRT."})],
    "Сохранить", async () => {
      await api("project/" + project.id + "/rule", {rule: input.value});
      return "Сохранено для новых запросов проекта.";
    });
}

function modelSelect(selected = "text") {
  return el("select", {}, ...Object.entries(names).map(([key, title]) =>
    el("option", {value: key, ...(selected === key ? {selected: ""} : {}), text: title})));
}

async function lesson(correction) {
  const project = state.project;
  const chat = await api("chat/" + state.chat);
  const feedback = [...chat.messages].reverse().find(m => m.role === "assistant" && !m.meta.notice);
  if (correction && !feedback) {
    open("Исправить ответ", el("p", {class: "feedback", text: "В этом чате пока нет ответа для исправления."}));
    return;
  }
  const fallback = feedback && [...chat.messages].reverse().find(m => m.role === "user" && m.id < feedback.id);
  const select = modelSelect(correction ? feedback.meta.owner : "text");
  const task = el("textarea", {rows: "2", required: "", maxlength: "3000",
    value: correction ? feedback.meta.task || fallback?.text || "" : ""});
  const originalTask = task.value;
  const attachment = el("textarea", {rows: "2", maxlength: "6000"});
  const desired = el("textarea", {rows: "4", required: "", maxlength: "6000"});
  const probe = el("textarea", {rows: "2", maxlength: "3000"});
  makeForm(correction ? "Исправить ответ" : "Хороший пример",
    [field("Модель", select), field("Задача", task), field("Исходный материал", attachment),
      field(correction ? "Как стоило ответить" : "Желаемый результат", desired),
      field("Новая формулировка для проверки", probe)],
    "Записать урок", async () => {
      const follow = correction && select.value === feedback.meta.owner && task.value === originalTask;
      const outcome = await api("project/" + project + "/lesson", {
        model: select.value, task: task.value, material: attachment.value, desired: desired.value, probe: probe.value,
        original: correction ? feedback.text : "", target: follow ? feedback.meta.topic || "" : "",
      });
      return "Урок №" + outcome.lesson + " записан. Примени его в меню «Дообучение и версии».";
    }, [el("p", {class: "description", text: "Код обучается на метках srt, vtt, csv. Материалы — pick, drop. Архитектор — subtitle, scenario, steps."})]);
}

async function versions() {
  const project = await api("project/" + state.project);
  const select = modelSelect();
  const list = el("div", {class: "group"});
  function display() {
    const model = select.value;
    const active = project.active[model];
    list.replaceChildren(...[0, ...project.versions.filter(v => v.model === model).map(v => v.id)].map(
      id => row(id ? "Версия " + id : "Стартовые веса", async () => {
        if (id !== active) {
          await api("project/" + project.id + "/rollback", {model, version: id});
          project.active[model] = id;
          display();
        }
      }, id === active ? "Активна" : "Включить", id === active)));
  }
  select.addEventListener("change", display);
  display();
  makeForm("Дообучение и версии", [field("Модель", select)], "Дообучить", async () => {
    const result = await api("project/" + project.id + "/train", {model: select.value});
    if (!result.accepted) return "Кандидат не активирован. " + [...result.regressions, ...result.missed].join(" · ");
    const data = await api("project/" + project.id);
    project.versions = data.versions;
    project.active = data.active;
    display();
    return "Версия " + result.version + " · " + result.quality + "/" + result.total + " проверок"
      + (result.probes ? " · новых формулировок: " + result.probes : "");
  }, [section("Сохранённые веса"), list]);
}

async function materials() {
  const project = await api("project/" + state.project);
  const name = el("input", {maxlength: "100", required: ""});
  const body = el("textarea", {rows: "5", required: "", maxlength: "60000"});
  const choose = el("input", {type: "file", accept: ".txt,.md,.srt,.vtt,.csv,text/plain"});
  choose.addEventListener("change", () => run(async () => {
    const file = choose.files[0];
    if (!file) return;
    if (file.size > 150000) throw new Error("Выбери текстовый файл до 150 КБ.");
    name.value = file.name;
    body.value = await file.text();
  }));
  const list = group(...project.files.map(f => row(f.name, () => { name.value = f.name; body.value = f.body; })));
  makeForm("Материалы", [field("Выбрать текстовый файл", choose), field("Имя материала", name),
    field("Текст", body)], "Сохранить", async () => {
    await api("project/" + project.id + "/file", {name: name.value, body: body.value});
    await materials();
  }, project.files.length ? [section("Файлы проекта"), list] : []);
}

async function personalization() {
  const data = (await loadIndex()).settings;
  const tint = el("input", {type: "range", min: ".25", max: ".97", step: ".01", value: data.tint});
  const color = el("input", {type: "color", value: data.color});
  const file = el("input", {type: "file", accept: "image/*"});
  let image = data.image;
  const reset = el("button", {type: "button", class: "toolbar", text: "Чёрный фон", click: () => {
    image = ""; color.value = "#150d22"; file.value = "";
  }});
  file.addEventListener("change", () => run(async () => {
    if (!file.files[0]) return;
    const url = URL.createObjectURL(file.files[0]);
    try {
      const original = new Image();
      original.src = url;
      await original.decode();
      const ratio = Math.min(1, 1400 / Math.max(original.width, original.height));
      const canvas = document.createElement("canvas");
      canvas.width = Math.max(1, Math.round(original.width * ratio));
      canvas.height = Math.max(1, Math.round(original.height * ratio));
      canvas.getContext("2d").drawImage(original, 0, 0, canvas.width, canvas.height);
      image = canvas.toDataURL("image/jpeg", .8);
    } catch (_) {
      throw new Error("Не удалось открыть фото. Выбери JPEG, PNG или WebP.");
    } finally {
      URL.revokeObjectURL(url);
    }
  }));
  makeForm("Персонализация", [field("Тонировка стекла", tint), field("Цвет фона", color),
    field("Изображение фона", file), field("", reset)], "Сохранить", async () => {
    await api("settings", {tint: Number(tint.value), color: color.value, image});
    await loadIndex();
    return "Сохранено.";
  });
}

async function run(fn) {
  try {
    await fn();
  } catch (error) {
    if (panel.open) {
      let message = $("panelBody").querySelector(".runtime-error");
      if (!message) {
        message = el("p", {class: "feedback runtime-error", role: "alert"});
        $("panelBody").append(message);
      }
      message.textContent = error.message;
    } else {
      open("Ошибка", el("p", {class: "feedback", text: error.message}));
    }
  }
}

async function init() {
  const data = await loadIndex();
  const chatID = data.selected;
  const selected = data.chats.find(c => c.id === chatID) || data.chats.find(c => c.project === data.projects[0]?.id);
  if (selected) await selectChat(selected.id);
  state.readiness = "Модели готовы";
  status();
  setTimeout(() => { state.readiness = ""; status(); }, 900);
}

$("projectsButton").addEventListener("click", () => run(projects));
$("optionsButton").addEventListener("click", () => run(options));
$("closePanel").addEventListener("click", () => panel.close());
$("composer").addEventListener("submit", event => {
  event.preventDefault();
  if (!prompt.value.trim() || state.busy || state.active?.state === "running") return;
  const text = prompt.value.trim();
  state.busy = true;
  sizeInput();
  run(async () => {
    try {
      await api("chat/" + state.chat + "/send", {text});
      if (prompt.value.trim() === text) prompt.value = "";
      await refresh();
    } finally {
      state.busy = false;
      sizeInput();
    }
  });
});
$("stop").addEventListener("click", () => run(async () => {
  await api("job/" + state.active.id + "/cancel", {});
  await refresh();
}));
prompt.addEventListener("input", sizeInput);
prompt.addEventListener("keydown", event => {
  if (event.key === "Enter" && !event.shiftKey && !event.isComposing && !matchMedia("(pointer: coarse)").matches) {
    event.preventDefault();
    $("composer").requestSubmit();
  }
});
history.addEventListener("scroll", () => {
  state.sticky = history.scrollHeight - history.scrollTop - history.clientHeight < 44;
  $("bottom").hidden = state.sticky;
}, {passive: true});
$("bottom").addEventListener("click", () => { state.sticky = true; bottom(); });
new ResizeObserver(syncBottom).observe(history);
if (window.visualViewport) {
  const adjust = () => {
    document.documentElement.style.setProperty("--viewport-height", window.visualViewport.height + "px");
    syncBottom();
  };
  window.visualViewport.addEventListener("resize", adjust);
  adjust();
}
let refreshing = false;
async function poll() {
  if (document.hidden || refreshing) return;
  refreshing = true;
  try {
    await refresh();
  } catch (_) {
    // A failed background refresh leaves the last visible conversation in place.
  } finally {
    refreshing = false;
  }
}
document.addEventListener("visibilitychange", poll);
window.addEventListener("pageshow", poll);
setInterval(poll, 200);
setInterval(status, 175);
run(init);
