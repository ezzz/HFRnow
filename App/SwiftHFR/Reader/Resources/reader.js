// SwiftHFR topic reader (LOT-083). Injected by the app as a user script in its own content world: the page itself runs no
// script (content JavaScript is off and the CSP says script-src 'none'). This file only adapts the DOM; every decision
// (which image loads, which link opens, which video plays) is taken by the app.
(() => {
  "use strict";
  const channel = window.webkit.messageHandlers.reader;
  const token = Number(document.documentElement.dataset.token);
  const proxied = (src) => "hfrreader://image/?u=" + encodeURIComponent(src);

  // Legacy's pictures for an image that failed (`$('img').error(…)`, `Classes/ObjCTopicHTMLRenderer.m:43` @ 87fe0d1c), served by the app.
  const failedPicture = (src) => "hfrreader://resource/" + (src.includes("https://reho.st") ? "photoDefaultClic.png" : "photoDefaultfailmini.png");

  const hostOf = (src) => {
    try { return new URL(src).host; } catch (error) { return ""; }
  };

  // A refused or failed avatar leaves its monogram, drawn under it by the builder.
  const dropAvatar = (img) => {
    const wrap = img.closest(".avatar-wrap");
    img.remove();
    if (wrap) { wrap.classList.remove("has-image"); }
  };

  // A refused or failed image shows legacy's placeholder picture where it stands, its link and its tap kept (#2030).
  // Returns how to put the picture back.
  const showFailure = (img, src) => {
    if (img.classList.contains("avatar")) {
      const wrap = img.closest(".avatar-wrap");
      const parent = img.parentNode;
      const next = img.nextSibling;
      dropAvatar(img);
      return () => {
        if (parent && parent.isConnected) { parent.insertBefore(img, next && next.parentNode === parent ? next : null); }
        if (wrap) { wrap.classList.add("has-image"); }
      };
    }
    img.setAttribute("src", failedPicture(src));
    return () => {};
  };

  // The pictures whose load failed, by source, with how to put each back: when a stop of the reader cut their loads, the app
  // asks for them again on return (#1187).
  const failedLoads = new Map();

  const load = (img, src) => {
    img.addEventListener("error", () => {
      const restore = showFailure(img, src);
      failedLoads.set(src, (failedLoads.get(src) || []).concat([() => { restore(); img.removeAttribute("src"); load(img, src); }]));
    }, { once: true });
    // A posted picture without a description is read as "Image", not as its file name (LOT-163).
    // HFR's [img] writes the address itself as the alt, so an alt that is empty or an address counts as none.
    if (img.classList.contains("hfrplusimg")) {
      const alt = img.getAttribute("alt") || "";
      if (alt === "" || alt === src || /^https?:/i.test(alt)) { img.setAttribute("alt", "Image"); }
    }
    // A personal smiley of a message is a button for VoiceOver (its tap opens the smiley sheet, #1682); its `alt` is the code.
    if (img.classList.contains("smileycustom") && img.closest(".content, .signature")) {
      img.setAttribute("role", "button");
      img.setAttribute("aria-label", "Smiley " + (img.getAttribute("alt") || "") + ", ouvrir la fiche");
    }
    // The viewer's list is the original `src` of the pictures this script loaded (the attribute itself is the proxied URL).
    img.dataset.viewerSrc = src;
    img.setAttribute("src", proxied(src));
  };

  const placeholder = (img, src) => {
    if (img.classList.contains("avatar")) { dropAvatar(img); return; }
    const button = document.createElement("button");
    button.type = "button";
    button.className = "image-tap";
    const host = hostOf(src);
    button.textContent = host ? "Image (" + host + ") · toucher pour charger" : "Image · toucher pour charger";
    button.setAttribute("aria-label", host ? "Charger l'image de " + host : "Charger l'image");
    button.addEventListener("click", (event) => {
      event.preventDefault();
      event.stopPropagation();
      // Consent is recorded by the app for this exact URL before the image is asked for.
      channel.postMessage({ type: "tap", token, url: src }).then((allowed) => {
        if (allowed === true) { button.replaceWith(img); load(img, src); }
      });
    });
    img.replaceWith(button);
  };

  const apply = (img, src, decision) => {
    if (decision === "load") { load(img, src); }
    else if (decision === "tap") { placeholder(img, src); }
    else { showFailure(img, src); }
  };

  document.addEventListener("click", (event) => {
    const target = event.target instanceof Element ? event.target : null;
    if (!target) { return; }
    // A loaded posted picture opens the viewer (LOT-109). Smileys and avatars have no `hfrplusimg` class (a personal smiley opens its
    // sheet, below, #1682); a picture that waits for a tap is no `img`, and a refused one has no `data-viewer-src`, so neither is in
    // the list the app receives. One that failed to load is: its tap opens the viewer on its own address, as legacy.
    const picture = target.closest("img.hfrplusimg");
    if (picture && picture.closest(".content, .signature")) {
      // A picture inside a closed spoiler is loaded but hidden: a swipe must not show it.
      const pictures = Array.from(document.querySelectorAll(".content img.hfrplusimg[data-viewer-src], .signature img.hfrplusimg[data-viewer-src]"))
        .filter((img) => !img.closest("table.spoiler:not(.open)"));
      const index = pictures.indexOf(picture);
      if (index >= 0) {
        event.preventDefault();
        // The link around a small thumbnail goes along: legacy's size rule (`linkedViewerURLForImage`, `MessagesView.swift:1190-1208`
        // @ 87fe0d1c, #2052), 200 px at most. The page never navigates; the app says whether the link is the picture's full size.
        const isSmall = picture.naturalWidth > 0 && picture.naturalHeight > 0 && picture.naturalWidth <= 200 && picture.naturalHeight <= 200;
        const anchor = isSmall ? picture.closest("a[href]") : null;
        channel.postMessage({ type: "image", token, urls: pictures.map((img) => img.dataset.viewerSrc), index, link: anchor ? anchor.href : null });
        return;
      }
    }
    // A personal smiley opens its sheet (#1682; legacy: `LinkItem.m:100-124` @ 87fe0d1c, whose `onClick` is only on
    // `images/perso/` smileys, the others are plain images). The class `smileycustom` is the parser's; the code is its `alt`. The
    // original `src` is the one this script recorded when it loaded the picture. Both are claims: the app checks them again.
    const smiley = target.closest("img.smileycustom");
    if (smiley && smiley.closest(".content, .signature") && smiley.dataset.viewerSrc) {
      event.preventDefault();
      channel.postMessage({ type: "smiley", token, code: smiley.getAttribute("alt") || "", src: smiley.dataset.viewerSrc });
      return;
    }
    // A blocklisted author's message: ▼ opens it, ▲ folds it (`LinkItem.m:270-287` @ 87fe0d1c, #2052). The focus follows the arrow.
    const fold = target.closest("article.blocked button[data-blocked]");
    if (fold) {
      event.preventDefault();
      const article = fold.closest("article.blocked");
      const opens = fold.dataset.blocked === "open";
      article.classList.toggle("open", opens);
      const other = article.querySelector(opens ? "button[data-blocked=close]" : "button[data-blocked=open]");
      if (other) { other.focus({ preventScroll: true }); }
      return;
    }
    // The date and the empty part of the header are the "+" too (`touchHeaderMessage(this,'message')`, `templatev2.htm:6-8`, #2052); the
    // avatar and the pseudo have their own menu, or none.
    const header = target.closest(".message > .header");
    const inHeader = header !== null && target.closest("button, a, .author, .avatar-wrap") === null;
    const menu = target.closest("button[data-menu]") || (inHeader ? header.querySelector("button[data-menu=message]") : null);
    if (menu) {
      event.preventDefault();
      // Only numbers and one of two names leave the page: the app decodes them and ignores anything else. The rectangle
      // (viewport coordinates) is where the app anchors the menu, as legacy's edit menu at the tapped point (issue #594).
      // After a pinch zoom `getBoundingClientRect` is in layout (CSS) coordinates: the visual viewport's offset and scale
      // bring it to what the user sees (both are 0 and 1 without zoom).
      const box = (inHeader ? target.closest(".date") || header : menu).getBoundingClientRect();
      const vv = window.visualViewport;
      const scale = vv && vv.scale > 0 ? vv.scale : 1;
      const offsetX = vv ? vv.offsetLeft : 0;
      const offsetY = vv ? vv.offsetTop : 0;
      channel.postMessage({
        type: "menu", token, post: Number(menu.dataset.post), source: menu.dataset.menu,
        x: (box.x - offsetX) * scale, y: (box.y - offsetY) * scale, width: box.width * scale, height: box.height * scale
      });
      return;
    }
    const blocked = target.closest("table.quote-blocked");
    if (blocked) {
      // Collapsed: any tap opens it, even on the header link. Open: only its own header (not a nested quote's, not its body) closes it, and its link still works.
      const onHeader = target.closest("b.s1")?.closest("table") === blocked;
      if (!blocked.classList.contains("open") || (onHeader && !target.closest("a"))) {
        event.preventDefault();
        blocked.classList.toggle("open");
        syncDisclosure(blocked);
        return;
      }
    }
    const spoiler = target.closest("table.spoiler");
    if (spoiler && !target.closest("a")) { spoiler.classList.toggle("open"); syncDisclosure(spoiler); }
  });

  // Accessibility (LOT-163). HFR draws quotes, code and spoilers as tables: VoiceOver would read "tableau, 1 ligne, 1 colonne".
  // Only attributes are set here, from what the page already holds; nothing is read back by the app.
  const headerOf = (table) => Array.from(table.querySelectorAll("b.s1, b.s1Topic")).find((b) => b.closest("table") === table) || null;
  // A spoiler's header, and a collapsed blocklisted quote's, is the button that opens it (its tap is a click, which VoiceOver's
  // double tap sends too). An opened blocklisted quote's header holds a link again, so it is no button (a button's children are
  // presentational). The pseudo a blocklisted quote hides on screen is never named here.
  function syncDisclosure(table) {
    const head = headerOf(table);
    if (!head) { return; }
    const open = table.classList.contains("open");
    if (table.classList.contains("spoiler") || !open) {
      head.setAttribute("role", "button");
      head.setAttribute("tabindex", "0");
      head.setAttribute("aria-expanded", open ? "true" : "false");
    } else {
      ["role", "tabindex", "aria-expanded"].forEach((name) => head.removeAttribute(name));
    }
    if (table.classList.contains("quote-hide-author") && !open) { head.setAttribute("aria-label", "Citation masquée"); }
    else { head.removeAttribute("aria-label"); }
    table.setAttribute("aria-label", groupName(table));
  }
  function groupName(table) {
    if (table.classList.contains("spoiler")) { return "Spoiler"; }
    if (table.classList.contains("code")) { return "Code"; }
    if (table.classList.contains("fixed")) { return "Texte préformaté"; }
    if (table.classList.contains("quote-hide-author") && !table.classList.contains("open")) { return "Citation masquée"; }
    const head = headerOf(table);
    const text = head ? head.textContent.replace(/\s+/g, " ").trim() : "";
    return text !== "" ? text : "Citation";
  }
  document.querySelectorAll("table.citation, table.oldcitation, table.quote, table.code, table.fixed, table.spoiler").forEach((table) => {
    table.setAttribute("role", "group");
    table.setAttribute("aria-label", groupName(table));
    if (table.matches(".spoiler, .quote-blocked")) { syncDisclosure(table); }
  });
  document.addEventListener("keydown", (event) => {
    const target = event.target instanceof Element ? event.target : null;
    if ((event.key === "Enter" || event.key === " ") && target && target.matches("[role=button][tabindex]") && target.closest("table")) {
      event.preventDefault();
      target.click();
    }
  });

  // Landing on a message (LOT-111): images that load after the first scroll push the message down, so the document keeps
  // it at the top until the user touches the page or every image has settled. WebKit has no scroll anchoring.
  let pinned = null;
  // `scrollY` right after the pin's own scroll: a scroll that moves away from it came from the user, including the ones that
  // send no touch, wheel or key event (VoiceOver, status-bar tap).
  let pinY = 0;
  let scheduleReport = () => {};
  // The landing is on the end of the page (`landOnEnd`): the end is what stays on screen while images load.
  let pinsEnd = false;
  const pinNow = () => {
    if (pinsEnd) { window.scrollTo(0, document.documentElement.scrollHeight); } else { pinned.scrollIntoView({ block: "start" }); }
    pinY = window.scrollY;
  };
  const releasePin = () => {
    if (pinned === null) { return; }
    pinned = null;
    scheduleReport(); // the landing may have produced no scroll event to report from
  };
  const settled = () => Array.from(document.images).every((img) => img.complete);
  let settleTimer = null;
  const repin = () => {
    if (pinned === null) { return; }
    pinNow();
    // A failed image takes a placeholder of another height after this handler (see `load` above): release only after one more
    // turn of the event loop, with a last scroll.
    clearTimeout(settleTimer);
    if (settled()) {
      settleTimer = setTimeout(() => {
        if (pinned !== null && settled()) { pinNow(); releasePin(); }
      }, 0);
    }
  };
  ["touchstart", "wheel", "keydown", "mousedown"].forEach((name) =>
    window.addEventListener(name, releasePin, { passive: true, capture: true }));

  // WebKit resets a new document's scroll view to its top when it applies the document's first layer-tree commit, which
  // drops a scroll made in that same commit: a landing or a refresh's restore opened at the top now and then (issue #642).
  // A scroll the app asks for waits two animation frames, which puts it in a later commit. It runs once: a second scroll
  // would undo a user's scroll that sends no event (VoiceOver, status-bar tap). The frames do not come while the page is
  // hidden: `ready` waits on them too (#1590), with a fallback timer.
  const afterFirstFrames = (scroll) => requestAnimationFrame(() => requestAnimationFrame(scroll));
  // WebKit's reset of a new document reaches the scroll view and the page at different times (#995): the scroll view at its
  // top while the page still holds the previous document's offset, or the page's own position pushed back after the scroll
  // view's reset. A reset still on its way to the page undid a restore made before it (`scrollY` 1000, then 0). So a scroll the
  // app asks for also waits until the page shows what the scroll view showed when it was asked (`from`, its reading top in CSS
  // pixels), for at most `agreementFrames` frames, after which it scrolls anyway. The member touching the page meanwhile
  // (`touchstart`, `wheel`, `keydown`, `mousedown`) cancels it: the page is theirs, as for the landing's pin. A scroll that
  // sends no event (VoiceOver, a status-bar tap) during the wait cannot be told from the reset by the page: the app's scroll
  // still runs after it, as it did after the two frames before #995, now up to half a second later.
  const agreementFrames = 30;
  // Counted, not timed: WebKit coarsens `performance.now()` to a millisecond, which a touch and an ask can share.
  let touches = 0;
  ["touchstart", "wheel", "keydown", "mousedown"].forEach((name) =>
    window.addEventListener(name, () => { touches += 1; }, { passive: true, capture: true }));
  // A touch that starts inside a block the member can scroll sideways ([fixed], [code], a wide table: `overflow-x` auto or
  // scroll, content wider than the box) belongs to that block, not to the page swipe (legacy `horizontalScrollTouch`,
  // MessagesView.swift:1102-1142 @ 87fe0d1c, #672). Reported on a change only, at `touchstart`: the app resets it at the next
  // touch, not at `touchend`, whose message could reach it before the drag ends (legacy's reason).
  const scrolls = (element) => element !== document.body && element !== document.documentElement
    && element.scrollWidth > element.clientWidth + 1 && ["auto", "scroll"].includes(getComputedStyle(element).overflowX);
  let lastInside = null;
  window.addEventListener("touchstart", (event) => {
    let element = event.target instanceof Element ? event.target : null;
    while (element && element !== document.body && !scrolls(element)) { element = element.parentElement; }
    const inside = element !== null && element !== document.body && scrolls(element);
    if (inside === lastInside) { return; }
    lastInside = inside;
    channel.postMessage({ type: "scroller", token, inside });
  }, { passive: true, capture: true });
  // While a text is selected, or for 1.5 s after a long press asked for the system menu, a drag belongs to the selection, not to
  // the page swipe (legacy `textInteractionState`, MessagesView.swift:1050-1097 @ 87fe0d1c, #534). Reported on a change only.
  let lastSelecting = false;
  let menuTimer = null;
  const hasSelection = () => {
    const selection = window.getSelection();
    return selection !== null && selection.rangeCount > 0 && selection.toString().trim().length > 0;
  };
  const reportSelecting = (active) => {
    if (active === lastSelecting) { return; }
    lastSelecting = active;
    channel.postMessage({ type: "selecting", token, active });
  };
  const refreshSelecting = () => reportSelecting(hasSelection());
  document.addEventListener("selectionchange", () => setTimeout(refreshSelecting, 0));
  document.addEventListener("contextmenu", () => {
    reportSelecting(true);
    clearTimeout(menuTimer);
    menuTimer = setTimeout(refreshSelecting, 1500);
  }, true);
  document.addEventListener("touchstart", () => { if (!hasSelection()) { reportSelecting(false); } }, { passive: true });
  window.addEventListener("blur", refreshSelecting);
  // Resolves true once it scrolled, false when the member touched the page first (the app then uncovers it, #1421).
  const afterAgreement = (from, scroll) => new Promise((done) => {
    const touchesWhenAsked = touches;
    let frames = 0;
    const step = () => {
      if (touches !== touchesWhenAsked) { done(false); return; }
      if (typeof from !== "number" || Math.abs(window.scrollY - from) <= 1 || frames >= agreementFrames) {
        scroll();
        done(true);
        return;
      }
      frames += 1;
      requestAnimationFrame(step);
    };
    afterFirstFrames(step);
  });
  document.addEventListener("load", repin, true);
  document.addEventListener("error", repin, true);
  // `loaded`: the page is shown and every picture has loaded or failed, or ten seconds have passed since the pictures were asked for.
  // It ends the spinner beside the title, as legacy's `onContentReady` (`didFinish`, or its 10 s resource limit:
  // `MessagesView.swift:1430-1439, 1448-1452` @ 87fe0d1c, #2030). One turn later: a failed picture has just taken its placeholder.
  let readyPosted = false;
  let loadedPosted = false;
  const postLoaded = () => {
    if (loadedPosted) { return; }
    loadedPosted = true;
    channel.postMessage({ type: "loaded", token });
  };
  const reportLoaded = () => setTimeout(() => { if (readyPosted && settled()) { postLoaded(); } }, 0);
  document.addEventListener("load", reportLoaded, true);
  document.addEventListener("error", reportLoaded, true);
  new ResizeObserver(repin).observe(document.documentElement);

  window.hfrReader = {
    // The pictures of `sources` whose loads a stop of the reader cut (#1187): a failed one is put back where it was and
    // asked again, one whose load never ended is asked again. Nothing else is fetched and the page does not move.
    retryImages: (sources) => {
      const wanted = new Set(sources);
      // First the loads that never ended, then the failed ones put back (which start their own load).
      // A cut load may end as `complete` with no picture and no `error`: only a picture that has its pixels is left alone.
      document.querySelectorAll("img[data-viewer-src]").forEach((img) => {
        const src = img.dataset.viewerSrc;
        if ((img.complete && img.naturalWidth > 0) || !wanted.has(src)) { return; }
        const current = img.getAttribute("src");
        img.removeAttribute("src");
        img.setAttribute("src", current);
      });
      for (const src of wanted) {
        const retries = failedLoads.get(src) || [];
        failedLoads.delete(src);
        retries.forEach((retry) => retry());
      }
      return true;
    },
    scrollToPost: (number) => {
      releasePin();
      const element = document.getElementById("t" + number);
      if (element) { afterFirstFrames(() => element.scrollIntoView({ block: "start" })); }
      return element !== null;
    },
    // A refresh's restore (LOT-186): `scrollY` counts from the bars' edge, so `y` is the reading top. `from` is the scroll
    // view's reading top when it was asked (`afterAgreement`). Answers the page's `scrollY` once scrolled, null when the
    // member took the page first.
    restoreScroll: (y, from) => afterAgreement(from, () => window.scrollTo(0, y)).then((ran) => (ran ? window.scrollY : null)),
    // "Citer extrait" / "Citer gras" (LOT-086): reports the selection and the message it sits in. Only a selection that starts
    // and ends inside the same message is reported: quoting message A with the words of message B would misattribute them.
    quoteSelection: (bold) => {
      const selection = window.getSelection();
      if (!selection || selection.rangeCount === 0 || selection.isCollapsed) { return false; }
      const text = selection.toString();
      if (text.trim().length === 0) { return false; }
      const messageOf = (node) => {
        const element = node instanceof Element ? node : (node ? node.parentElement : null);
        return element ? element.closest("article[data-post]") : null;
      };
      const article = messageOf(selection.anchorNode);
      if (article === null || article !== messageOf(selection.focusNode)) { return false; }
      channel.postMessage({ type: "quote", token, post: Number(article.dataset.post), text: Array.from(text).slice(0, 20000).join(""), bold: bold === true });
      return true;
    },
    // Scrolls to the message and keeps it there while the page settles. `from` as for `restoreScroll`.
    landOnPost: (number, from) => {
      const element = document.getElementById("t" + number);
      if (element) {
        afterAgreement(from, () => {
          pinsEnd = false;
          element.scrollIntoView({ block: "start" });
          if (settled()) { pinned = null; scheduleReport(); } else { pinned = element; pinY = window.scrollY; }
        });
      }
      return element !== null;
    },
    // Scrolls to the end of the page and keeps it on screen while the page settles (legacy `scrollToBottom`,
    // MessagesView.swift:2681-2718 @ 87fe0d1c, #2032). `from` as for `restoreScroll`.
    landOnEnd: (from) => {
      afterAgreement(from, () => {
        pinsEnd = true;
        pinned = document.documentElement;
        pinNow();
        if (settled()) { pinned = null; scheduleReport(); }
      });
      return true;
    }
  };

  // The topmost message on screen, reported when scrolling pauses (the app's WebKit reset watch reads it; nothing is stored).
  const topPost = () => {
    const posts = document.querySelectorAll("article[data-post]:not(.continuation)");
    for (const post of posts) {
      const box = post.getBoundingClientRect();
      if (box.bottom <= 1) { continue; }
      // The first message below the top edge counts only when it is on screen: one entirely below the viewport is unread.
      return box.top < window.innerHeight ? Number(post.dataset.post) : null;
    }
    return null;
  };
  let reported = null;
  let timer = null;
  scheduleReport = () => {
    clearTimeout(timer);
    timer = setTimeout(() => {
      const post = topPost();
      if (post !== null && post !== reported) {
        reported = post;
        channel.postMessage({ type: "position", token, post });
      }
    }, 500);
  };
  // The page's end on screen (legacy `notifyScrollState`, MessagesView.swift:1013-1035 @ 87fe0d1c: `scrollY + innerHeight`
  // within 2 points of the bottom), reported on a change only: the app shows the end-of-page bar (#820). Only a pinch zoom
  // reads the visual viewport: on iOS its `pageTop` comes back from the UI process later than `scrollY`, so a scroll event
  // read it stale and the way back to the top went unreported (#924, CI job 133081541823).
  let atEnd = null;
  const reportEdge = () => {
    const vv = window.visualViewport;
    const zoomed = vv !== null && vv !== undefined && vv.scale > 1.01;
    const bottom = zoomed ? vv.pageTop + vv.height : window.scrollY + window.innerHeight;
    const height = Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0);
    const now = height - bottom <= 2;
    if (now !== atEnd) {
      atEnd = now;
      channel.postMessage({ type: "edge", token, bottom: now });
    }
  };
  new ResizeObserver(reportEdge).observe(document.documentElement);
  if (window.visualViewport) {
    window.visualViewport.addEventListener("resize", reportEdge, { passive: true });
    window.visualViewport.addEventListener("scroll", reportEdge, { passive: true });
  }

  window.addEventListener("scroll", () => {
    if (pinned !== null && Math.abs(window.scrollY - pinY) > 4) { releasePin(); }
    if (pinned === null) { scheduleReport(); }
    reportEdge();
  }, { passive: true });

  // `ready` means presented, not parsed (#1590): the screen drops its spinner and shows the web view on it, and a text-only
  // page changes nothing after this point, so a frame WebKit never presented stayed blank. Two animation frames pass only
  // once WebKit has rendered the page; a web view that renders none (not in a window yet) is given a second, then reports.
  const postReady = () => {
    if (readyPosted) { return; }
    readyPosted = true;
    channel.postMessage({ type: "ready", token });
    reportLoaded();
  };
  const announceReady = () => {
    setTimeout(postReady, 1000);
    afterFirstFrames(postReady);
  };

  const images = Array.from(document.querySelectorAll("img[src]"));
  const sources = images.map((img) => img.getAttribute("src"));
  channel.postMessage({ type: "images", token, urls: sources })
    .then((decisions) => images.forEach((img, index) => apply(img, sources[index], decisions[index])))
    .catch(() => images.forEach((img, index) => apply(img, sources[index], "block")))
    .finally(() => { announceReady(); reportEdge(); setTimeout(postLoaded, 10000); });
})();
