"use strict";
(() => {
  if (!window.ladnoStudioSmoke || !window.ladnostudio) return;
  const {api, bridge} = window.ladnostudio;
  const pause = ms => new Promise(resolve => setTimeout(resolve, ms));
  const assert = (condition, message) => { if (!condition) throw new Error(message); };
  async function waitReply(chat) {
    for (let count = 0; count < 240; count++) {
      const snapshot = await api("chat/" + chat);
      if (snapshot.job?.state !== "running") return snapshot;
      await pause(70);
    }
    throw new Error("Запрос не завершился.");
  }
  async function run() {
    await window.ladnostudio.ready;
    const index = await api("index");
    const initial = index.chats.find(({project}) => project === 1).id;
    if (index.projects.some(p => p.name === "Проверка правила")) {
      assert((await api("chat/" + initial)).messages.length > 1, "История не восстановлена.");
      const project = index.projects.find(p => p.name === "Проверка правила");
      assert(project.rule === "Начинай сцену с действия", "Правило не восстановлено.");
      await bridge("capture", {value: "restored"});
      return;
    }
    await pause(700);
    document.getElementById("projectsButton").click();
    await pause(400);
    assert(document.getElementById("panel").open, "Меню проектов не открылось.");
    await bridge("capture", {value: "projects"});
    await pause(3200);
    document.getElementById("closePanel").click();
    await api("chat/" + initial + "/send", {text: "Можешь объяснить, что называют дробью?"});
    assert((await waitReply(initial)).messages.at(-1).text.includes("равных частей"), "Ответ на вопрос не получен.");
    const title = await api("project", {name: "Проверка правила"});
    await api("project/" + title.project + "/rule", {rule: "Начинай сцену с действия"});
    await api("project/" + title.project + "/file", {name: "Сцена.txt", body: "Курьер: Я здесь.\nОткрывается дверь.\nКурьер: Документы."});
    const other = await api("project/" + title.project + "/chat", {});
    await api("chat/" + other.chat + "/send", {text: "Собери сценарий из материалов проекта"});
    const composed = await waitReply(other.chat);
    assert(composed.messages.at(-1).text.startsWith("Открывается дверь."), "Правило не применилось в новом чате.");
    await api("chat/" + initial + "/send", {text: "Сделай титры для второй сцены «Курьера»"});
    const subs = await waitReply(initial);
    const file = subs.messages.at(-1).meta.file;
    assert(file?.name === "scene-2.srt" && file.body.includes("00:00:04,000") && !file.body.includes("Ну, в общем"), "SRT не получен.");
    await api("chat/" + initial + "/send", {text: "Открой http://127.0.0.1:18787/ и найди, что на странице сказано про призма"});
    await pause(650);
    await bridge("capture", {value: "working"});
    const page = await waitReply(initial);
    assert(page.messages.at(-1).text.includes("разлагает белый свет"), "WebKit не дочитал JS-страницу.");
    assert(page.job.events.some(([, text]) => text === "Читает страницу"), "Этап браузера не записан.");
    assert(page.messages.at(-1).meta.source?.url.includes("18787"), "URL источника потерян.");
    await bridge("smoke", {value: JSON.stringify({passed: true, checks: ["models", "text", "project-rule", "srt", "javascript-page"],
      stages: page.job.events, file}, null, 2)});
  }
  run().catch(error => bridge("smoke", {value: JSON.stringify({passed: false, message: error.message, stack: error.stack})}));
})();
