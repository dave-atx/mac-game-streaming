// Folded sections, the contents list and copy buttons. The page works without it: every section can still be opened.
(function () {
  "use strict";
  var toc = document.getElementById("toc");
  var wide = window.matchMedia("(min-width: 64rem)");
  var sections = Array.prototype.slice.call(document.querySelectorAll("main details"));

  // The contents list is always shown beside the page on a wide screen, and a menu at the top on a narrow one.
  function layout() {
    toc.open = wide.matches;
  }
  layout();
  wide.addEventListener("change", layout);

  // Going to a heading opens the sections it's in, including a folded section whose own heading it is.
  function reveal(hash) {
    var id = decodeURIComponent((hash || "").slice(1));
    var target = id && document.getElementById(id);
    if (!target) return;
    for (var el = target; el; el = el.parentElement) {
      if (el.tagName === "DETAILS" && el !== toc) el.open = true;
    }
    target.scrollIntoView();
  }
  toc.addEventListener("click", function (e) {
    var a = e.target.closest("a[href^='#']");
    if (!a) return;
    e.preventDefault();
    history.pushState(null, "", a.hash);
    reveal(a.hash);
    if (!wide.matches) toc.open = false;
  });
  window.addEventListener("hashchange", function () {
    reveal(location.hash);
  });
  reveal(location.hash);

  toc.querySelectorAll("[data-fold]").forEach(function (button) {
    button.addEventListener("click", function () {
      var open = button.dataset.fold === "open";
      sections.forEach(function (d) {
        d.open = open;
      });
    });
  });

  // Highlight the contents entry for the heading at the top of the window.
  var links = {};
  toc.querySelectorAll("a[href^='#']").forEach(function (a) {
    links[decodeURIComponent(a.hash.slice(1))] = a;
  });
  var headings = Array.prototype.slice.call(document.querySelectorAll("main h2[id], main h3[id]"));
  var current;
  // Whether a heading is hidden in a closed section. (WebKit still lays out what a closed <details> hides.)
  function folded(el) {
    for (var summary = null; el && el.tagName !== "MAIN"; el = el.parentElement) {
      if (el.tagName === "SUMMARY") summary = el;
      if (el.tagName === "DETAILS" && !el.open && summary !== el.firstElementChild) return true;
      if (el.tagName === "DETAILS") summary = null;
    }
    return false;
  }
  function spy() {
    var active;
    for (var i = 0; i < headings.length; i++) {
      var h = headings[i];
      if (folded(h)) continue;
      if (h.getBoundingClientRect().top > 160) break; // just below where a jump puts a heading
      active = h;
    }
    var link = active && links[active.id];
    if (link === current) return;
    if (current) current.removeAttribute("aria-current");
    if (link) link.setAttribute("aria-current", "true");
    current = link;
    // Show a part's steps in the contents only while reading that part, so the list stays short.
    toc.querySelectorAll("li.here").forEach(function (li) {
      li.classList.remove("here");
    });
    for (var li = link && link.parentElement; li && li !== toc; li = li.parentElement) {
      if (li.tagName === "LI") li.classList.add("here");
    }
  }
  window.addEventListener("scroll", spy, { passive: true });
  document.addEventListener("toggle", spy, true);
  spy();

  // A copy button on each code block: most of them are Terminal commands.
  if (!navigator.clipboard) return;
  document.querySelectorAll("main pre").forEach(function (pre) {
    var button = document.createElement("button");
    button.type = "button";
    button.className = "copy";
    button.textContent = "Copy";
    button.addEventListener("click", function () {
      var code = pre.querySelector("code") || pre;
      navigator.clipboard.writeText(code.textContent.replace(/\n$/, "")).then(function () {
        button.textContent = "Copied";
        setTimeout(function () {
          button.textContent = "Copy";
        }, 1500);
      });
    });
    pre.appendChild(button);
  });
})();
