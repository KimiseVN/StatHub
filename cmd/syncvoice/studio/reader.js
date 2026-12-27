"use strict";

// The page of the e-reader: cards on a grid of 6 by 12 under its clock.
const renderReader = (() => {
  const columns = 6, lines = 12;
  const names = {
    weather: "Thời tiết", ai: "Hạn mức AI", computer: "Máy tính", events: "Lịch hôm nay", reminders: "Nhắc việc",
    forecast: "Dự báo", later: "Sắp tới", countdowns: "Đếm ngược", servers: "Máy chủ", extraAI: "AI khác",
  };
  const checks = {
    hideAI: [["claude", "Claude"], ["codex", "Codex"], ["antigravity", "Antigravity"]],
    hideStats: [["short", "Hạn mức 5 giờ"], ["week", "Hạn mức tuần"], ["session", "Token phiên này"], ["today", "Token hôm nay"], ["tokens", "Token tuần này"], ["requests", "Yêu cầu tuần này"]],
    hideComputer: [["cpu", "CPU"], ["ram", "RAM"], ["disk", "Ổ đĩa"], ["gpu", "GPU"], ["cputemp", "Nhiệt CPU"], ["gputemp", "Nhiệt GPU"], ["fan", "Quạt"], ["network", "Mạng"], ["uptime", "Thời gian bật"]],
    hideWeather: [["details", "Độ ẩm, gió, UV"], ["place", "Địa điểm"]],
  };
  const grid = byID("reader-grid"), list = byID("reader-list"), place = byID("reader-place");
  let draft, server = "", undo = [], selected = "ai", page = 0, gesture;

  const clone = value => JSON.parse(JSON.stringify(value));
  const widget = (layout = draft, id = selected) => layout.widgets.find(item => item.id === id);
  const report = message => { byID("reader-status").textContent = message ? studioText(message) : ""; };
  const covers = (a, b) => !a.hidden && !b.hidden && a.page === b.page &&
    a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
  const fits = (item, layout) => [item.x, item.y, item.w, item.h].every(Number.isInteger) &&
    item.x >= 0 && item.y >= 0 && item.w >= 2 && item.h >= 2 && item.x + item.w <= columns && item.y + item.h <= lines &&
    !layout.widgets.some(other => other.id !== item.id && covers(item, other));

  // The first empty place for a card, its own page first, smaller if it must be.
  function room(item, layout) {
    for (const [w, h] of [[item.w, item.h], [item.w, 3], [2, 2]]) {
      for (const at of [item.page, 0, 1, 2]) {
        for (let y = 0; y + h <= lines; y++) {
          for (let x = 0; x + w <= columns; x++) {
            const candidate = {...item, page: at, x, y, w, h, hidden: false};
            if (fits(candidate, layout)) return candidate;
          }
        }
      }
    }
  }

  function save() {
    action("reader-layout", 0, "", {Value: JSON.stringify(draft)});
  }
  function commit(next) {
    if (JSON.stringify(next) === JSON.stringify(draft)) return;
    undo.push(draft);
    if (undo.length > 25) undo.shift();
    draft = next;
    report("");
    paint();
    save();
  }
  function change(values, swap = false) {
    const next = clone(draft), item = widget(next), candidate = {...item, ...values};
    if (!candidate.hidden && swap && !fits(candidate, next)) {
      const other = next.widgets.find(one => one.id !== item.id && !one.hidden && one.page === candidate.page &&
        one.x === candidate.x && one.y === candidate.y && one.w === item.w && one.h === item.h);
      if (other) Object.assign(other, {page: item.page, x: item.x, y: item.y});
    }
    if (!candidate.hidden && !fits(candidate, next)) return report("Widget cần đủ chỗ trống trong lưới.");
    Object.assign(item, candidate);
    page = item.page;
    commit(next);
  }
  function toggle() {
    const next = clone(draft), item = widget(next);
    if (!item.hidden) item.hidden = true;
    else {
      const found = room(item, next);
      if (!found) return report("Widget cần đủ chỗ trống trong lưới.");
      Object.assign(item, found);
      page = item.page;
    }
    commit(next);
  }

  function paint() {
    if (!draft) return;
    const item = widget();
    for (const tab of document.querySelectorAll("[data-reader-page]")) tab.setAttribute("aria-pressed", String(Number(tab.dataset.readerPage) === page));
    byID("reader-size").value = draft.size;
    grid.replaceChildren(...draft.widgets.filter(one => !one.hidden && one.page === page).map(one => {
      const card = document.createElement("div"), title = document.createElement("strong"), sample = document.createElement("span"), grip = document.createElement("span");
      card.className = "reader-card";
      card.dataset.readerWidget = one.id;
      card.tabIndex = 0;
      card.setAttribute("role", "button");
      card.setAttribute("aria-pressed", String(one.id === selected));
      card.style.gridArea = (one.y + 1) + " / " + (one.x + 1) + " / span " + one.h + " / span " + one.w;
      title.textContent = studioText(names[one.id]);
      sample.className = "reader-sample " + (one.id === "ai" ? draft.aiStyle : one.id);
      const hidden = one.id === "ai" ? draft.hideAI : one.id === "computer" ? draft.hideComputer : [];
      const shown = one.id === "ai" ? checks.hideAI : one.id === "computer" ? checks.hideComputer : [];
      sample.textContent = shown.filter(([id]) => !hidden.includes(id)).map(([, label]) => studioText(label)).join(" · ");
      grip.className = "layout-resize";
      grip.hidden = one.id !== selected;
      card.append(title, sample, grip);
      return card;
    }));
    const query = byID("reader-search").value.trim().toLocaleLowerCase();
    list.replaceChildren(...draft.widgets.map(one => {
      const row = document.createElement("div"), name = document.createElement("button"), eye = document.createElement("input");
      row.className = "reader-row";
      name.type = "button";
      name.dataset.readerWidget = one.id;
      name.setAttribute("aria-pressed", String(one.id === selected));
      name.textContent = studioText(names[one.id]);
      const where = document.createElement("span");
      where.className = "lbl";
      where.textContent = one.hidden ? studioText("Đã ẩn") : studioText("Trang " + (one.page + 1));
      name.append(where);
      eye.type = "checkbox";
      eye.checked = !one.hidden;
      eye.dataset.readerShow = one.id;
      eye.setAttribute("aria-label", studioText(names[one.id]));
      row.hidden = !name.textContent.toLocaleLowerCase().includes(query);
      row.append(eye, name);
      return row;
    }));
    byID("reader-title").textContent = studioText(names[selected]);
    byID("reader-toggle").textContent = studioText(item.hidden ? "Hiện widget" : "Ẩn widget");
    byID("reader-widget-page").value = String(item.page);
    byID("reader-widget-page").disabled = item.hidden;
    byID("reader-widget-size").value = item.size;
    for (const key of ["x", "y", "w", "h"]) {
      const input = place.elements.namedItem(key);
      input.value = item[key] + (key === "x" || key === "y" ? 1 : 0);
      input.disabled = item.hidden;
    }
    place.querySelector("button").disabled = item.hidden;
    for (const group of document.querySelectorAll("[data-reader-options]")) group.hidden = group.dataset.readerOptions !== selected;
    byID("reader-ai-style").value = draft.aiStyle;
    for (const check of document.querySelectorAll("[data-reader-checks] input")) {
      check.checked = !draft[check.closest("[data-reader-checks]").dataset.readerChecks].includes(check.value);
    }
    byID("reader-undo").disabled = !undo.length;
  }

  for (const group of document.querySelectorAll("[data-reader-checks]")) {
    for (const [value, name] of checks[group.dataset.readerChecks]) {
      const label = document.createElement("label"), check = document.createElement("input"), text = document.createElement("span");
      label.className = "row";
      check.type = "checkbox";
      check.value = value;
      text.textContent = name;
      label.append(check, text);
      group.append(label);
      check.addEventListener("change", () => {
        const next = clone(draft), key = group.dataset.readerChecks, hidden = new Set(next[key]);
        if (check.checked) hidden.delete(value);
        else hidden.add(value);
        next[key] = checks[key].map(([id]) => id).filter(id => hidden.has(id));
        commit(next);
      });
    }
  }

  const main = pages.get("reader");
  main.addEventListener("click", event => {
    const tab = event.target.closest("[data-reader-page]"), pick = event.target.closest("button[data-reader-widget]");
    if (tab) page = Number(tab.dataset.readerPage);
    else if (pick) {
      selected = pick.dataset.readerWidget;
      if (!widget().hidden) page = widget().page;
    } else return;
    paint();
  });
  list.addEventListener("change", event => {
    if (!event.target.dataset.readerShow) return;
    selected = event.target.dataset.readerShow;
    toggle();
    paint();
  });
  byID("reader-search").addEventListener("input", paint);
  byID("reader-toggle").addEventListener("click", toggle);
  byID("reader-size").addEventListener("change", event => commit({...clone(draft), size: event.target.value}));
  byID("reader-ai-style").addEventListener("change", event => commit({...clone(draft), aiStyle: event.target.value}));
  byID("reader-widget-size").addEventListener("change", event => change({size: event.target.value}));
  byID("reader-widget-page").addEventListener("change", event => {
    const next = clone(draft), item = widget(next);
    const found = room({...item, page: Number(event.target.value)}, {widgets: next.widgets.filter(one => one.id !== item.id)});
    if (!found || found.page !== Number(event.target.value)) {
      paint();
      return report("Widget cần đủ chỗ trống trong lưới.");
    }
    const same = {...item, page: found.page};
    Object.assign(item, fits(same, next) ? same : found);
    page = item.page;
    commit(next);
  });
  place.addEventListener("submit", event => {
    event.preventDefault();
    const value = key => Number(place.elements.namedItem(key).value);
    change({x: value("x") - 1, y: value("y") - 1, w: value("w"), h: value("h")});
  });
  byID("reader-undo").addEventListener("click", () => {
    if (!undo.length) return;
    draft = undo.pop();
    paint();
    save();
  });
  // The PC fills in the first layout for an empty one.
  byID("reader-reset").addEventListener("click", () => {
    if (!draft) return;
    undo.push(draft);
    action("reader-layout", 0, "", {Value: "{}"});
  });
  main.addEventListener("keydown", event => {
    if (!draft || event.target.closest("input,select")) return;
    if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "z") {
      event.preventDefault();
      byID("reader-undo").click();
    } else if (event.key === "Delete" && !widget().hidden) {
      event.preventDefault();
      toggle();
    }
  });

  grid.addEventListener("pointerdown", event => {
    const card = event.target.closest(".reader-card");
    if (!card || event.button !== 0) return;
    selected = card.dataset.readerWidget;
    const resize = Boolean(event.target.closest(".layout-resize"));
    paint();
    const size = grid.getBoundingClientRect();
    gesture = {id: event.pointerId, card: grid.querySelector('[data-reader-widget="' + selected + '"]'), resize,
      startX: event.clientX, startY: event.clientY, stepX: (size.width + 6) / columns, stepY: (size.height + 6) / lines};
    grid.setPointerCapture(event.pointerId);
  });
  grid.addEventListener("pointermove", event => {
    if (!gesture || gesture.id !== event.pointerId) return;
    const x = Math.round((event.clientX - gesture.startX) / gesture.stepX) * gesture.stepX;
    const y = Math.round((event.clientY - gesture.startY) / gesture.stepY) * gesture.stepY;
    if (gesture.resize) {
      gesture.card.style.marginRight = -x + "px";
      gesture.card.style.marginBottom = -y + "px";
    } else gesture.card.style.transform = "translate(" + x + "px," + y + "px)";
  });
  function release(event) {
    if (!gesture || gesture.id !== event.pointerId) return;
    const {resize, startX, startY, stepX, stepY} = gesture;
    gesture = undefined;
    const dx = Math.round((event.clientX - startX) / stepX), dy = Math.round((event.clientY - startY) / stepY);
    paint();
    if (event.type !== "pointerup" || !dx && !dy) return;
    const item = widget();
    change(resize ? {w: item.w + dx, h: item.h + dy} : {x: item.x + dx, y: item.y + dy}, !resize);
  }
  grid.addEventListener("pointerup", release);
  grid.addEventListener("pointercancel", release);

  return layout => {
    byID("reader-editor").hidden = !layout;
    byID("reader-none").hidden = Boolean(layout);
    byID("reader-reset").hidden = byID("reader-undo").hidden = !layout;
    if (!layout) return;
    // Only what changed on the PC replaces what is being edited here.
    const next = JSON.stringify(layout);
    if (next === server || gesture) return;
    server = next;
    draft = JSON.parse(next);
    paint();
  };
})();
