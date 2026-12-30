/* X Language Official Website — Interactive Controls */
(function () {
  "use strict";

  const root = document.documentElement;
  const THEME_KEY = "xlang-theme";
  // Explicit language preference only; legacy `xlang-lang` values were written
  // automatically on every visit, so they are intentionally ignored.
  const LANG_KEY = "xlang-lang-pref";

  function readStoredLang() {
    try {
      const value = localStorage.getItem(LANG_KEY);
      return value === "en" || value === "zh" ? value : null;
    } catch (_) {
      return null;
    }
  }

  // Follow the browser / operating-system language when the visitor has not
  // explicitly chosen a language on this site yet.
  function detectSystemLang() {
    const candidates = [];
    if (navigator.languages && navigator.languages.length) {
      for (let i = 0; i < navigator.languages.length; i++) candidates.push(navigator.languages[i]);
    }
    if (navigator.language) candidates.push(navigator.language);
    for (let i = 0; i < candidates.length; i++) {
      const tag = String(candidates[i] || "").toLowerCase();
      if (tag === "zh" || tag.indexOf("zh-") === 0) return "zh";
      if (tag === "en" || tag.indexOf("en-") === 0) return "en";
    }
    return "en";
  }

  function applyTheme(theme) {
    const t = theme === "light" ? "light" : "dark";
    root.setAttribute("data-theme", t);
    try {
      localStorage.setItem(THEME_KEY, t);
    } catch (_) {}
  }

  function applyLang(lang, options) {
    const l = lang === "en" ? "en" : "zh";
    const persist = Boolean(options && options.persist);
    root.setAttribute("data-lang", l);
    root.setAttribute("lang", l === "en" ? "en" : "zh-CN");
    const body = document.body;
    if (body) {
      const title = l === "en" ? body.dataset.titleEn : body.dataset.titleZh;
      if (title) document.title = title;
    }
    const langBtn = document.getElementById("lang-toggle");
    if (langBtn) {
      langBtn.textContent = l === "en" ? "中文" : "EN";
      langBtn.setAttribute("aria-label", l === "en" ? "切换为中文" : "Switch to English");
    }
    if (persist) {
      try {
        localStorage.setItem(LANG_KEY, l);
      } catch (_) {}
    }
    try {
      document.dispatchEvent(new CustomEvent("xlang:langchange", { detail: { lang: l, persisted: persist } }));
    } catch (_) {
      const ev = document.createEvent("CustomEvent");
      ev.initCustomEvent("xlang:langchange", false, false, { lang: l, persisted: persist });
      document.dispatchEvent(ev);
    }
  }

  // Initialize theme and language as early as possible to avoid a language flash.
  let savedTheme = "dark";
  try {
    savedTheme = localStorage.getItem(THEME_KEY) || "dark";
  } catch (_) {}
  let currentLang = readStoredLang() || detectSystemLang();

  applyTheme(savedTheme);
  applyLang(currentLang, { persist: false });

  function syncSystemLanguage() {
    if (readStoredLang()) return;
    const next = detectSystemLang();
    if (next !== currentLang) {
      currentLang = next;
      applyLang(next, { persist: false });
    }
  }

  if (typeof window !== "undefined" && window.addEventListener) {
    window.addEventListener("languagechange", syncSystemLanguage);
    window.addEventListener("storage", function (ev) {
      if (ev && ev.key === LANG_KEY) {
        const stored = readStoredLang();
        const next = stored || detectSystemLang();
        if (next !== currentLang) {
          currentLang = next;
          applyLang(next, { persist: false });
        }
      }
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", function () {
      applyLang(currentLang, { persist: false });
      bindInteractions();
    });
  } else {
    applyLang(currentLang, { persist: false });
    bindInteractions();
  }

  function copyText(text) {
    if (navigator.clipboard && navigator.clipboard.writeText) {
      return navigator.clipboard.writeText(text);
    }
    return new Promise(function (resolve, reject) {
      try {
        const ta = document.createElement("textarea");
        ta.value = text;
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        document.execCommand("copy");
        document.body.removeChild(ta);
        resolve();
      } catch (err) {
        reject(err);
      }
    });
  }

  function bindInteractions() {
    // Theme toggle
    const themeBtn = document.getElementById("theme-toggle");
    if (themeBtn) {
      themeBtn.addEventListener("click", function () {
        const current = root.getAttribute("data-theme") === "light" ? "light" : "dark";
        applyTheme(current === "light" ? "dark" : "light");
      });
    }

    // Language toggle (explicit choice is remembered; without one the site
    // keeps following the browser / system language)
    const langBtn = document.getElementById("lang-toggle");
    if (langBtn) {
      langBtn.addEventListener("click", function () {
        const current = root.getAttribute("data-lang") === "en" ? "en" : "zh";
        currentLang = current === "en" ? "zh" : "en";
        applyLang(currentLang, { persist: true });
      });
    }

    // Mobile nav toggle
    const mobileToggle = document.getElementById("mobile-toggle");
    const navLinks = document.getElementById("nav-links");
    if (mobileToggle && navLinks) {
      mobileToggle.addEventListener("click", function () {
        const open = navLinks.classList.toggle("open");
        mobileToggle.setAttribute("aria-expanded", String(open));
      });
    }

    // Interactive code tabs
    document.querySelectorAll("[data-tabs]").forEach(function (group) {
      const buttons = group.querySelectorAll("[data-tab-target]");
      const panels = group.querySelectorAll("[data-tab-panel]");
      buttons.forEach(function (btn) {
        btn.addEventListener("click", function () {
          const target = btn.getAttribute("data-tab-target");
          buttons.forEach(function (b) {
            b.classList.toggle("active", b === btn);
            b.setAttribute("aria-selected", String(b === btn));
          });
          panels.forEach(function (p) {
            p.classList.toggle("active", p.getAttribute("data-tab-panel") === target);
          });
        });
      });
    });

    // Copy-to-clipboard buttons
    document.querySelectorAll("[data-copy-target]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        const selector = btn.getAttribute("data-copy-target");
        const el = selector ? document.querySelector(selector) : null;
        if (!el) return;
        const text = el.innerText.replace(/\n$/, "");
        copyText(text).then(function () {
          const isEn = root.getAttribute("data-lang") === "en";
          const orig = btn.innerHTML;
          btn.classList.add("copied");
          btn.textContent = isEn ? "Copied" : "已复制";
          setTimeout(function () {
            btn.classList.remove("copied");
            btn.innerHTML = orig;
          }, 1600);
        });
      });
    });

    // Stdlib layer filter (on /docs/)
    const filterGroup = document.getElementById("stdlib-filter");
    if (filterGroup) {
      const btns = filterGroup.querySelectorAll("[data-layer]");
      const rows = document.querySelectorAll("#stdlib-table tbody tr[data-layer]");
      btns.forEach(function (btn) {
        btn.addEventListener("click", function () {
          const layer = btn.getAttribute("data-layer");
          btns.forEach(function (b) {
            b.classList.toggle("active", b === btn);
          });
          rows.forEach(function (row) {
            const match = layer === "all" || row.getAttribute("data-layer") === layer;
            row.style.display = match ? "" : "none";
          });
        });
      });
    }
  }
})();
