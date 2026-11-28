/* Gutter gestures and native text selection share a line-selection model. */
(() => {
  "use strict";
  const config = window.diffSelectionConfig;
  if (!config) return;
  const rows = [...document.querySelectorAll("[data-row]")];
  const changed = rows.filter(row => row.dataset.changed === "true");
  const byID = new Map(rows.map(row => [row.dataset.row, row]));
  const changedIndex = new Map(
    changed.map((row, index) => [row.dataset.row, index]));
  const headers = new Map(
    [...document.querySelectorAll("[data-hunk-header]")]
      .map(header => [Number(header.dataset.hunkHeader), header]));
  const counts = new Map();
  let rendered = new Set();
  let renderedFocus = null;
  let renderedBusy = null;
  let renderedCount = -1;
  let selected = new Set(config.selection || []);
  let anchor = config.anchor || null;
  let busy = false;
  let pointer = null;
  let textGesture = null;
  let frame = 0;
  let lastY = 0;
  let focusID = config.focus || changed[0]?.dataset.row;
  const live = document.getElementById("line-selection-status");
  const hunkOf = id => Number(id.split(":")[0]);
  const range = (first, last) => {
    const a = changedIndex.get(first);
    const b = changedIndex.get(last);
    if (a === undefined || b === undefined) return [last];
    return changed.slice(Math.min(a, b), Math.max(a, b) + 1)
      .map(row => row.dataset.row);
  };
  const strings = config.strings;
  const countText = count =>
    (count === 1 ? strings.countOne : strings.count)
      .replace("%d", String(count));

  function render() {
    const affected = new Set();
    function setRow(id, checked) {
      const row = byID.get(id);
      if (!row || row.dataset.changed !== "true") return;
      row.classList.toggle("line-selected", checked);
      row.querySelector(".gutter-control")
        .setAttribute("aria-checked", String(checked));
      const hunk = hunkOf(id);
      counts.set(hunk, (counts.get(hunk) || 0) + (checked ? 1 : -1));
      affected.add(hunk);
    }
    for (const id of rendered) if (!selected.has(id)) setRow(id, false);
    for (const id of selected) if (!rendered.has(id)) setRow(id, true);
    if (renderedFocus !== focusID) {
      byID.get(renderedFocus)?.querySelector(".gutter-control")
        ?.setAttribute("tabindex", "-1");
      byID.get(focusID)?.querySelector(".gutter-control")
        ?.setAttribute("tabindex", "0");
      renderedFocus = focusID;
    }
    if (renderedBusy !== busy) {
      headers.forEach((_, hunk) => affected.add(hunk));
    }
    for (const hunk of affected) {
      const header = headers.get(hunk);
      const count = counts.get(hunk) || 0;
      const label = count ? countText(count) : "";
      header.querySelector(".line-count").textContent = label;
      header.querySelector(".line-count").title = label;
      header.querySelector(".line-clear").hidden = !count;
      header.querySelectorAll("[data-line-action]").forEach(button => {
        button.textContent = count
          ? button.dataset.selectedTitle : button.dataset.wholeTitle;
        button.title = button.textContent;
        button.setAttribute("aria-label", count
          ? `${button.textContent}: ${label}` : button.dataset.wholeLabel);
        button.disabled = busy || header.dataset.blocked === "true";
      });
      header.querySelector(".line-clear").disabled = busy;
    }
    if (live && renderedCount !== selected.size) {
      live.textContent = countText(selected.size);
    }
    renderedCount = selected.size;
    renderedBusy = busy;
    rendered = new Set(selected);
  }

  function choose(id, meta, shift, original = selected) {
    if (shift) {
      selected = new Set(meta ? original : []);
      range(anchor || id, id).forEach(value => selected.add(value));
      if (!anchor) anchor = id;
    } else {
      selected = new Set(meta ? original : []);
      if (meta && selected.has(id)) selected.delete(id);
      else selected.add(id);
      anchor = id;
    }
    focusID = id;
    render();
  }

  function rowAt(y) {
    if (!changed.length) return null;
    let low = 0, high = changed.length;
    while (low < high) {
      const middle = Math.floor((low + high) / 2);
      if (changed[middle].getBoundingClientRect().bottom < y) low = middle + 1;
      else high = middle;
    }
    const next = changed[Math.min(low, changed.length - 1)];
    const previous = changed[Math.max(0, low - 1)];
    return Math.abs(previous.getBoundingClientRect().bottom - y) <
           Math.max(0, next.getBoundingClientRect().top - y) ? previous : next;
  }

  function updateDrag() {
    if (!pointer) return;
    const row = rowAt(lastY);
    if (!row) return;
    const target = row.dataset.row;
    if (pointer.dragging && target === pointer.end) return;
    pointer.end = target;
    if (target !== pointer.start || pointer.dragging) {
      pointer.dragging = true;
      selected = new Set(pointer.meta ? pointer.original : []);
      range(pointer.start, target).forEach(id => selected.add(id));
      anchor = pointer.start;
      focusID = target;
      render();
    }
  }

  function scrollDrag() {
    frame = 0;
    if (!pointer) return;
    const edge = 36;
    let delta = 0;
    if (lastY < edge) delta = -Math.ceil((edge - lastY) / 4);
    else if (lastY > innerHeight - edge) {
      delta = Math.ceil((lastY - innerHeight + edge) / 4);
    }
    if (delta) {
      window.scrollBy(0, delta);
      updateDrag();
    }
    frame = requestAnimationFrame(scrollDrag);
  }

  document.addEventListener("pointerdown", event => {
    if (busy || event.button !== 0) return;
    const row = event.target.closest("[data-row]");
    const gutter = event.target.closest(".old, .new");
    if (gutter && row?.dataset.changed === "true") {
      event.preventDefault();
      const original = new Set(selected);
      choose(row.dataset.row, event.metaKey, event.shiftKey, original);
      row.querySelector(".gutter-control").focus({ preventScroll: true });
      pointer = {
        id: event.pointerId, start: row.dataset.row, original,
        meta: event.metaKey, dragging: false, target: gutter
      };
      lastY = event.clientY;
      gutter.setPointerCapture(event.pointerId);
      frame = requestAnimationFrame(scrollDrag);
    } else if (row && event.target.closest(".text")) {
      textGesture = { original: new Set(selected), clicked: row?.dataset.row };
    }
  });
  document.addEventListener("pointermove", event => {
    if (!pointer || pointer.id !== event.pointerId) return;
    lastY = event.clientY;
    updateDrag();
  });

  function finishPointer() {
    if (frame) cancelAnimationFrame(frame);
    frame = 0;
    pointer = null;
  }
  document.addEventListener("pointercancel", () => {
    finishPointer();
    textGesture = null;
  });
  document.addEventListener("lostpointercapture", finishPointer);
  document.addEventListener("pointerup", event => {
    if (pointer) {
      if (pointer.id !== event.pointerId) return;
      lastY = event.clientY;
      updateDrag();
      const capture = pointer;
      finishPointer();
      if (capture.target.hasPointerCapture(capture.id)) {
        capture.target.releasePointerCapture(capture.id);
      }
      if (capture.dragging) {
        byID.get(focusID)?.querySelector(".gutter-control")
          ?.focus({ preventScroll: true });
      }
    } else if (textGesture) {
      const gesture = textGesture;
      textGesture = null;
      // The browser finishes its native selection before deriving line state.
      setTimeout(() => selectFromText(gesture), 0);
    }
  });

  function selectFromText(gesture) {
    if (busy) return;
    const selection = window.getSelection();
    if (!selection || selection.rangeCount < 1) return;
    const touched = [];
    if (selection.isCollapsed) {
      const id = gesture.clicked || selection.anchorNode?.parentElement
        ?.closest("[data-row]")?.dataset.row;
      if (byID.get(id)?.dataset.changed === "true") touched.push(id);
    } else {
      for (const row of rows) {
        const text = row.querySelector(".text");
        const content = document.createRange();
        content.selectNodeContents(text);
        if (text.firstChild) content.setStart(text.firstChild, 0);
        if (text.lastChild) {
          content.setEnd(text.lastChild, text.lastChild.textContent.length);
        }
        // Strict intersection excludes an endpoint at the next row's start.
        for (let index = 0; index < selection.rangeCount; index++) {
          const chosen = selection.getRangeAt(index);
          if (chosen.compareBoundaryPoints(Range.END_TO_START, content) < 0 &&
              chosen.compareBoundaryPoints(Range.START_TO_END, content) > 0) {
            touched.push(row.dataset.row);
            break;
          }
        }
      }
    }
    if (touched.length && touched.every(id => gesture.original.has(id))) return;
    selected = new Set(touched.filter(id =>
      byID.get(id)?.dataset.changed === "true"));
    anchor = [...selected][0] || null;
    render();
  }

  document.addEventListener("keydown", event => {
    const gutter = event.target.closest(".gutter-control");
    if (!gutter) {
      if (event.shiftKey || (event.metaKey && event.key.toLowerCase() === "a")) {
        textGesture = { original: new Set(selected) };
      }
      return;
    }
    if (event.code === "Space") {
      event.preventDefault();
      return;
    }
    if (event.key === "Escape") {
      event.preventDefault();
      finishPointer();
      textGesture = null;
      selected.clear();
      anchor = null;
      render();
      return;
    }
    if (event.key !== "ArrowUp" && event.key !== "ArrowDown") return;
    event.preventDefault();
    const id = gutter.closest("[data-row]").dataset.row;
    const index = changedIndex.get(id);
    const direction = event.key === "ArrowUp" ? -1 : 1;
    const target = changed[
      Math.max(0, Math.min(changed.length - 1, index + direction))];
    if (event.shiftKey) {
      if (!anchor) anchor = id;
      choose(target.dataset.row, event.metaKey, true);
    }
    focusID = target.dataset.row;
    render();
    target.querySelector(".gutter-control").focus();
  });
  document.addEventListener("keyup", event => {
    if (textGesture && !event.target.closest(".gutter-control")) {
      const gesture = textGesture;
      textGesture = null;
      selectFromText(gesture);
    }
  });

  document.addEventListener("click", event => {
    // Accessibility activation generates a click without a pointer gesture.
    const accessibleGutter = event.target.closest(".gutter-control");
    if (event.detail === 0 && accessibleGutter && !busy) {
      const row = accessibleGutter.closest("[data-row]");
      if (row?.dataset.changed === "true") {
        choose(row.dataset.row, event.metaKey, event.shiftKey);
      }
      return;
    }
    const clear = event.target.closest(".line-clear");
    if (clear && !busy) {
      const hunk = Number(
        clear.closest("[data-hunk-header]").dataset.hunkHeader);
      selected = new Set([...selected].filter(id => hunkOf(id) !== hunk));
      if (anchor && hunkOf(anchor) === hunk) anchor = null;
      const nearby = changed.find(row => hunkOf(row.dataset.row) === hunk);
      if (nearby) focusID = nearby.dataset.row;
      render();
      nearby?.querySelector(".gutter-control")?.focus({ preventScroll: true });
      return;
    }
    const button = event.target.closest("[data-line-action]");
    if (!button || button.disabled || busy) return;
    const hunk = Number(button.closest("[data-hunk-header]").dataset.hunkHeader);
    const subset = [...selected].filter(id => hunkOf(id) === hunk);
    const actionRows = subset.length ? subset : changed
      .filter(row => hunkOf(row.dataset.row) === hunk)
      .map(row => row.dataset.row);
    busy = true;
    render();
    window.webkit.messageHandlers.controller.postMessage({
      action: "lineSelection", operation: button.dataset.lineAction,
      generation: config.generation,
      hunk, rows: actionRows, selection: [...selected], anchor, focus: focusID,
      scrollY: window.scrollY
    });
  });

  // Exposed for native completion and deterministic WebView integration tests.
  window.diffLineSelection = {
    state: () => ({ rows: [...selected], anchor, focus: focusID }),
    complete: () => {
      busy = false;
      render();
    }
  };
  render();
  window.scrollTo(0, config.scrollY || 0);
  if (config.restoreFocus) {
    (byID.get(focusID)?.querySelector(".gutter-control")
      || document.querySelector("[data-line-action]"))
      ?.focus({ preventScroll: true });
  }
})();
