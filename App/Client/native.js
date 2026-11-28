"use strict";
(() => {
  const handler = window.webkit?.messageHandlers?.ladnostudio;
  if (!handler) return;
  const bridge = (op, data = {}) => handler.postMessage({op, ...data});
  const loader = async name => {
    const raw = await bridge("asset", {name: "models/" + name});
    if (!name.endsWith(".f32")) return JSON.parse(raw);
    return Uint8Array.from(atob(raw), char => char.charCodeAt(0)).buffer;
  };
  const runtime = new CoreRuntime.Runtime({
    state: () => bridge("state"),
    seed: () => bridge("asset", {name: "fixtures/courier.txt"}),
    save: state => bridge("save", {state}),
    load: loader,
    browse: (url, topic, job) => bridge("browse", {url, topic, job}),
    cancel: job => bridge("cancel", {job}).catch(() => {}),
    export: (program, cues) => bridge("export", {program, cues}),
  });
  const ready = runtime.start();
  window.ladnostudio = {
    bridge,
    ready,
    api: async (path, data) => {
      await ready;
      return runtime.api(path, data);
    },
    share: file => bridge("share", file),
  };
})();
