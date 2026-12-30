/* X Language API Documentation Portal */
(function () {
  "use strict";

  const FEATURED_MODULES = [
    "builtins",
    "errors",
    "strings",
    "bytes",
    "lists",
    "maps",
    "json",
    "regex",
    "bigint",
    "math",
    "filesystem",
    "io",
    "net",
    "http",
    "tls",
    "sync",
    "time",
    "os",
    "process",
  ];

  const KIND_META = {
    function: { code: "f", zh: "函数", en: "Functions", short: "fn", cls: "k-fn" },
    record: { code: "r", zh: "记录", en: "Records", short: "rec", cls: "k-rec" },
    choice: { code: "c", zh: "选择类型", en: "Choices", short: "ch", cls: "k-ch" },
    interface: { code: "i", zh: "接口", en: "Interfaces", short: "iface", cls: "k-iface" },
    newtype: { code: "t", zh: "类型", en: "Types", short: "type", cls: "k-ty" },
    alias: { code: "t", zh: "类型", en: "Types", short: "alias", cls: "k-ty" },
    constant: { code: "k", zh: "常量", en: "Constants", short: "const", cls: "k-const" },
  };

  const CODE_TO_KIND = {
    f: "function",
    r: "record",
    c: "choice",
    i: "interface",
    t: "alias",
    k: "constant",
  };

  const CATEGORY_LABELS_ZH = {
    builtins: "内建",
    "core/algorithms": "核心 · 算法",
    "core/data": "核心 · 数据",
    "core/encoding": "核心 · 编码",
    "core/lang": "核心 · 语言",
    "core/math": "核心 · 数学",
    "core/text": "核心 · 文本",
    "platform/fs": "平台 · 文件系统",
    "platform/io": "平台 · 输入输出",
    "platform/net": "平台 · 网络",
    "platform/os": "平台 · 操作系统",
    "platform/process": "平台 · 进程",
    "platform/sync": "平台 · 同步",
    "platform/time": "平台 · 时间",
    "ext/arch": "扩展 · 架构",
    "ext/compat-c": "扩展 · C23 兼容",
    "ext/compat-go": "扩展 · Go 兼容",
    "ext/compat-rust": "扩展 · Rust 兼容",
    "ext/compat-zig": "扩展 · Zig 兼容",
    "ext/compression": "扩展 · 压缩",
    "ext/crypto": "扩展 · 密码学",
    "ext/database": "扩展 · 数据库",
    "ext/debug": "扩展 · 调试",
    "ext/http": "扩展 · HTTP",
    "ext/image": "扩展 · 图像",
    "ext/system": "扩展 · 系统",
    "ext/tls": "扩展 · TLS",
  };

  const PAGE_SIZE = 200;

  const state = {
    index: null,
    modulesByName: new Map(),
    moduleCache: new Map(),
    searchIndex: null,
    searchPromise: null,
    layer: "all",
    query: "",
    activeModule: null,
    activeKind: "all",
    modFilter: "",
    showInternal: false,
    renderLimit: PAGE_SIZE,
    openCats: new Set(["builtins"]),
    searchResultsLimit: 80,
  };

  const elSidebar = document.getElementById("api-sidebar");
  const elBackdrop = document.getElementById("api-backdrop");
  const elSidebarToggle = document.getElementById("api-sidebar-toggle");
  const elTree = document.getElementById("api-sidebar-tree");
  const elContent = document.getElementById("api-content");
  const elSearch = document.getElementById("api-search-input");
  const elLayerTabs = document.getElementById("api-layer-tabs");

  function isEn() {
    return document.documentElement.getAttribute("data-lang") === "en";
  }

  function t(zh, en) {
    return isEn() ? en : zh;
  }

  function categoryLabel(cat) {
    if (isEn()) return cat;
    return CATEGORY_LABELS_ZH[cat] || cat;
  }

  function localizedSummary(mod) {
    if (isEn()) return mod.summary || "";
    return mod.summary_zh || mod.summary || "";
  }

  function localizedDoc(entry) {
    if (!entry) return "";
    if (isEn()) return entry.doc || "";
    return entry.doc_zh || entry.doc || "";
  }

  function esc(str) {
    return String(str == null ? "" : str)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function copyText(text, btn) {
    const done = function () {
      if (!btn) return;
      const orig = btn.innerHTML;
      btn.classList.add("copied");
      btn.textContent = t("已复制", "Copied");
      setTimeout(function () {
        btn.classList.remove("copied");
        btn.innerHTML = orig;
      }, 1500);
    };
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(done).catch(done);
    } else {
      try {
        const ta = document.createElement("textarea");
        ta.value = text;
        ta.style.position = "fixed";
        ta.style.opacity = "0";
        document.body.appendChild(ta);
        ta.select();
        document.execCommand("copy");
        document.body.removeChild(ta);
      } catch (_) {}
      done();
    }
  }

  const KW_SET = new Set([
    "module", "import", "export", "function", "naked", "method", "record", "choice",
    "interface", "newtype", "alias", "constant", "let", "mutable", "self", "if",
    "then", "else", "when", "while", "loop", "for", "in", "break", "continue",
    "return", "type", "named", "is", "as", "where", "and", "or", "not", "true",
    "false", "none", "until", "through", "from", "concurrently", "wait", "any",
    "try", "catch", "finally", "throw",
  ]);
  const PRIM_SET = new Set([
    "integer", "float", "boolean", "character", "string", "unit", "Channel",
    "StringBuilder", "Option", "Result", "Error", "ErrorKind",
  ]);

  function highlightSig(sig) {
    const re = /(\/\/[^\n]*|"(?:\\.|[^"\\])*"|`[^`]*`|'(?:\\.|[^'\\])*'|\b\d+(?:\.\d+)?\b|\b[A-Za-z_][A-Za-z0-9_]*\b|->|=>)/g;
    let out = "";
    let last = 0;
    let m;
    while ((m = re.exec(sig)) !== null) {
      if (m.index > last) out += esc(sig.slice(last, m.index));
      const tok = m[0];
      if (tok.startsWith("//")) {
        out += '<span class="cmt">' + esc(tok) + "</span>";
      } else if (tok.startsWith('"') || tok.startsWith("`") || tok.startsWith("'")) {
        out += '<span class="str">' + esc(tok) + "</span>";
      } else if (tok === "->" || tok === "=>") {
        out += '<span class="op">' + esc(tok) + "</span>";
      } else if (/^\d/.test(tok)) {
        out += '<span class="num">' + esc(tok) + "</span>";
      } else if (KW_SET.has(tok)) {
        out += '<span class="kw">' + esc(tok) + "</span>";
      } else if (PRIM_SET.has(tok) || /^[A-Z][A-Za-z0-9_]*$/.test(tok)) {
        out += '<span class="ty">' + esc(tok) + "</span>";
      } else {
        out += esc(tok);
      }
      last = re.lastIndex;
    }
    if (last < sig.length) out += esc(sig.slice(last));
    return out;
  }

  function deriveShortName(modName, kindCode, fullName) {
    if (kindCode === "f") {
      const prefix = modName + "_";
      if (fullName.startsWith(prefix) && fullName.length > prefix.length) {
        return fullName.slice(prefix.length);
      }
    } else if (kindCode === "k") {
      const prefix = modName.toUpperCase() + "_";
      if (fullName.startsWith(prefix) && fullName.length > prefix.length) {
        return fullName.slice(prefix.length);
      }
    }
    return fullName;
  }

  const CJK_CHAR = /[\u3400-\u9fff\uf900-\ufaff，。；：、！？（）【】“”‘’《》〈〉…—]/;

  function tidyCjkSpaces(text) {
    return String(text || "").replace(/([\u3400-\u9fff\uf900-\ufaff，。；：、！？（）【】“”‘’《》〈〉…—])[ \t]+(?=[\u3400-\u9fff\uf900-\ufaff，。；：、！？（）【】“”‘’《》〈〉…—])/g, "$1");
  }

  function joinDocLines(lines) {
    if (!lines.length) return "";
    let out = lines[0];
    for (let i = 1; i < lines.length; i++) {
      const prev = out.slice(-1);
      const next = lines[i].slice(0, 1);
      out += CJK_CHAR.test(prev) && CJK_CHAR.test(next) ? "" : " ";
      out += lines[i];
    }
    return tidyCjkSpaces(out);
  }

  function formatInlineDoc(text) {
    return esc(text).replace(/`([^`]+)`/g, "<code>$1</code>");
  }

  function renderDoc(text, modName, isModuleDoc) {
    if (!text) return "";
    const lines = text.replace(/\r\n/g, "\n").split("\n");
    if (isModuleDoc && lines.length > 0) {
      const first = lines[0].trim();
      if (/^X standard library(?:\s+compatibility layer)?\s*:/i.test(first) || /^X\s*标准库(?:兼容层)?\s*[:：]/.test(first)) {
        lines.shift();
        while (lines.length > 0 && !lines[0].trim()) lines.shift();
      }
    }
    const blocks = [];
    let para = [];
    let bullets = [];

    function flushPara() {
      if (para.length > 0) {
        blocks.push("<p>" + formatInlineDoc(joinDocLines(para)) + "</p>");
        para = [];
      }
    }
    function flushBullets() {
      if (bullets.length > 0) {
        blocks.push("<ul>" + bullets.map(function (b) { return "<li>" + formatInlineDoc(tidyCjkSpaces(b)) + "</li>"; }).join("") + "</ul>");
        bullets = [];
      }
    }

    for (let i = 0; i < lines.length; i++) {
      const t = lines[i].trim();
      if (!t) {
        flushPara();
        flushBullets();
        continue;
      }
      if (/^[-*]\s+/.test(t)) {
        flushPara();
        bullets.push(t.replace(/^[-*]\s+/, ""));
      } else if (bullets.length > 0 && /^\s{2,}/.test(lines[i])) {
        bullets[bullets.length - 1] += " " + t;
      } else {
        flushBullets();
        para.push(t);
      }
    }
    flushPara();
    flushBullets();
    return blocks.join("");
  }

  function updateSearchPlaceholder() {
    if (!elSearch) return;
    elSearch.placeholder = t("搜索模块或符号 (/)", "Search modules or symbols (/)");
  }

  function closeDrawer() {
    if (elSidebar) elSidebar.classList.remove("open");
    if (elBackdrop) elBackdrop.classList.remove("show");
  }

  function parseRoute() {
    const params = new URLSearchParams(window.location.search);
    let mod = params.get("m");
    let sym = window.location.hash ? decodeURIComponent(window.location.hash.slice(1)) : "";
    if (!mod && sym && state.modulesByName.has(sym)) {
      mod = sym;
      sym = "";
    }
    return { mod: mod || "", sym: sym || "" };
  }

  function setRoute(mod, sym, replace) {
    let url = "/api/";
    if (mod) url += "?m=" + encodeURIComponent(mod);
    if (sym) url += "#" + encodeURIComponent(sym);
    if (replace) {
      window.history.replaceState({ mod, sym }, "", url);
    } else {
      window.history.pushState({ mod, sym }, "", url);
    }
  }

  function totalDecls(c) {
    return (c.fn || 0) + (c.rec || 0) + (c.ch || 0) + (c.iface || 0) + (c.ty || 0) + (c.const || 0);
  }

  function renderSidebar() {
    if (!state.index || !elTree) return;
    const q = state.query.trim().toLowerCase();
    const groups = new Map();

    for (const mod of state.index.modules) {
      if (state.layer !== "all" && mod.layer !== state.layer) continue;
      if (
        q &&
        !mod.name.toLowerCase().includes(q) &&
        !(mod.summary || "").toLowerCase().includes(q) &&
        !(mod.summary_zh || "").toLowerCase().includes(q) &&
        !mod.category.toLowerCase().includes(q) &&
        !categoryLabel(mod.category).toLowerCase().includes(q)
      ) {
        continue;
      }
      if (!groups.has(mod.category)) groups.set(mod.category, []);
      groups.get(mod.category).push(mod);
    }

    if (groups.size === 0) {
      elTree.innerHTML = '<div class="api-empty-small">' + esc(t("无匹配模块（右侧可查看全局符号结果）", "No matching modules (see global symbol results)")) + "</div>";
      return;
    }

    const parts = [];
    for (const [cat, list] of groups.entries()) {
      const activeInCat = list.some(function (m) { return m.name === state.activeModule; });
      const isOpen = Boolean(q) || state.layer !== "all" || activeInCat || state.openCats.has(cat);
      parts.push('<div class="api-cat' + (isOpen ? " open" : "") + '" data-cat="' + esc(cat) + '">');
      parts.push(
        '<button class="api-cat-btn" type="button" data-toggle-cat="' + esc(cat) + '">' +
        '<span class="api-cat-arrow">›</span>' +
        '<span class="api-cat-name">' + esc(categoryLabel(cat)) + "</span>" +
        '<span class="api-cat-count">' + list.length + "</span>" +
        "</button>"
      );
      parts.push('<div class="api-cat-list">');
      for (const m of list) {
        const isActive = m.name === state.activeModule;
        parts.push(
          '<a class="api-mod-link' + (isActive ? " active" : "") + '" href="/api/?m=' + encodeURIComponent(m.name) + '" data-open-mod="' + esc(m.name) + '">' +
          "<span>" + esc(m.name) + "</span>" +
          '<span class="api-mod-num">' + totalDecls(m.counts) + "</span>" +
          "</a>"
        );
      }
      parts.push("</div></div>");
    }

    elTree.innerHTML = parts.join("");

    elTree.querySelectorAll("[data-toggle-cat]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        const cat = btn.getAttribute("data-toggle-cat");
        const wrapper = btn.closest(".api-cat");
        if (!wrapper) return;
        const willOpen = !wrapper.classList.contains("open");
        wrapper.classList.toggle("open", willOpen);
        if (willOpen) state.openCats.add(cat);
        else state.openCats.delete(cat);
      });
    });

    elTree.querySelectorAll("[data-open-mod]").forEach(function (a) {
      a.addEventListener("click", function (ev) {
        if (ev.metaKey || ev.ctrlKey || ev.shiftKey) return;
        ev.preventDefault();
        const modName = a.getAttribute("data-open-mod");
        closeDrawer();
        openModule(modName, "", false);
      });
    });

    const activeLink = elTree.querySelector(".api-mod-link.active");
    if (activeLink && !q) {
      setTimeout(function () {
        const treeRect = elTree.getBoundingClientRect();
        const linkRect = activeLink.getBoundingClientRect();
        if (linkRect.top < treeRect.top) {
          elTree.scrollTop -= (treeRect.top - linkRect.top) + 12;
        } else if (linkRect.bottom > treeRect.bottom) {
          elTree.scrollTop += (linkRect.bottom - treeRect.bottom) + 12;
        }
      }, 0);
    }
  }

  function ensureSearchIndex() {
    if (state.searchIndex) return Promise.resolve(state.searchIndex);
    if (!state.searchPromise) {
      state.searchPromise = fetch("/api/data/search.json?v=20261229g")
        .then(function (res) {
          if (!res.ok) throw new Error("Failed to load search index");
          return res.json();
        })
        .then(function (data) {
          state.searchIndex = data;
          return data;
        });
    }
    return state.searchPromise;
  }

  function renderGlobalSearch() {
    const q = state.query.trim().toLowerCase();
    if (!q) {
      if (state.activeModule) openModule(state.activeModule, "", true);
      else renderOverview();
      return;
    }

    const modMatches = state.index.modules.filter(function (m) {
      return (
        m.name.toLowerCase().includes(q) ||
        m.category.toLowerCase().includes(q) ||
        categoryLabel(m.category).toLowerCase().includes(q) ||
        (m.summary || "").toLowerCase().includes(q) ||
        (m.summary_zh || "").toLowerCase().includes(q)
      );
    }).slice(0, 24);

    const header =
      '<div class="api-breadcrumb"><a href="/api/" id="api-back-home">' +
      esc(t("API 总览", "API Overview")) +
      "</a> <span>/</span> <span>" +
      esc(t("搜索", "Search")) +
      ": <code>" + esc(state.query.trim()) + "</code></span></div>" +
      '<h1 class="api-title">' + esc(t("全局搜索结果", "Global Search Results")) + "</h1>";

    let modHtml = "";
    if (modMatches.length > 0) {
      modHtml =
        '<h2 class="api-section-title">' + esc(t("匹配模块", "Matching Modules")) + " (" + modMatches.length + ")</h2>" +
        '<div class="api-mod-grid">' +
        modMatches.map(function (m) {
          return (
            '<a class="api-mod-card" href="/api/?m=' + encodeURIComponent(m.name) + '" data-open-mod="' + esc(m.name) + '">' +
            '<div class="api-mod-card-head"><code>' + esc(m.name) + '</code><span class="badge ' + layerBadgeClass(m.layer) + '">' + esc(categoryLabel(m.category)) + "</span></div>" +
            "<p>" + esc(localizedSummary(m)) + "</p>" +
            '<div class="api-mod-card-meta">' + formatCountsShort(m.counts) + "</div>" +
            "</a>"
          );
        }).join("") +
        "</div>";
    }

    elContent.innerHTML =
      header +
      modHtml +
      '<h2 class="api-section-title">' + esc(t("匹配符号", "Matching Symbols")) + '</h2>' +
      '<div id="api-sym-results" class="api-loading">' + esc(t("正在检索全部符号索引…", "Searching symbol index…")) + "</div>";

    bindModuleLinks(elContent);
    const backHome = document.getElementById("api-back-home");
    if (backHome) {
      backHome.addEventListener("click", function (ev) {
        ev.preventDefault();
        state.query = "";
        elSearch.value = "";
        state.activeModule = null;
        setRoute("", "", false);
        renderSidebar();
        renderOverview();
      });
    }

    ensureSearchIndex()
      .then(function (si) {
        if (state.query.trim().toLowerCase() !== q) return;
        const container = document.getElementById("api-sym-results");
        if (!container) return;

        const exact = [];
        const prefix = [];
        const substr = [];
        const syms = si.symbols;
        const mods = si.modules;

        for (let i = 0; i < syms.length; i++) {
          const row = syms[i];
          const modName = mods[row[0]];
          const kindCode = row[1];
          const fullName = row[2];
          const shortName = deriveShortName(modName, kindCode, fullName);
          const line = row[3];
          const internal = row[4] === 1;
          const fnLow = fullName.toLowerCase();
          const snLow = shortName.toLowerCase();
          const qualLow = modName.toLowerCase() + "." + snLow;

          if (snLow === q || fnLow === q || qualLow === q) {
            exact.push({ modName, kindCode, fullName, shortName, line, internal });
          } else if (snLow.startsWith(q) || fnLow.startsWith(q) || qualLow.startsWith(q)) {
            if (prefix.length < 250) prefix.push({ modName, kindCode, fullName, shortName, line, internal });
          } else if (snLow.includes(q) || fnLow.includes(q) || qualLow.includes(q)) {
            if (substr.length < 250) substr.push({ modName, kindCode, fullName, shortName, line, internal });
          }
        }

        const merged = exact.concat(prefix, substr);
        if (merged.length === 0) {
          container.className = "api-empty";
          container.textContent = t("没有找到匹配的符号。", "No matching symbols found.");
          return;
        }

        const shown = merged.slice(0, state.searchResultsLimit);
        container.className = "api-search-list";
        container.innerHTML =
          '<div class="api-search-meta">' +
          esc(t("显示前 " + shown.length + " 项（共命中 " + merged.length + "+ 项）", "Showing " + shown.length + " of " + merged.length + "+ matches")) +
          "</div>" +
          shown.map(function (r) {
            const kind = CODE_TO_KIND[r.kindCode] || "function";
            const km = KIND_META[kind];
            const href = "/api/?m=" + encodeURIComponent(r.modName) + "#" + encodeURIComponent(r.fullName);
            return (
              '<a class="api-search-row" href="' + href + '" data-jump-mod="' + esc(r.modName) + '" data-jump-sym="' + esc(r.fullName) + '">' +
              '<span class="api-kind-badge ' + km.cls + '">' + km.short + "</span>" +
              '<span class="api-search-sym"><strong>' + esc(r.modName + "." + r.shortName) + "</strong>" +
              (r.shortName !== r.fullName ? ' <small class="api-search-raw">' + esc(r.fullName) + "</small>" : "") +
              "</span>" +
              '<span class="api-search-mod">' + esc(r.modName) + ":L" + r.line + "</span>" +
              "</a>"
            );
          }).join("");

        container.querySelectorAll("[data-jump-mod]").forEach(function (a) {
          a.addEventListener("click", function (ev) {
            if (ev.metaKey || ev.ctrlKey || ev.shiftKey) return;
            ev.preventDefault();
            const m = a.getAttribute("data-jump-mod");
            const s = a.getAttribute("data-jump-sym");
            state.query = "";
            if (elSearch) elSearch.value = "";
            closeDrawer();
            openModule(m, s, false);
          });
        });
      })
      .catch(function (err) {
        const container = document.getElementById("api-sym-results");
        if (container) {
          container.className = "api-empty";
          container.textContent = err.message;
        }
      });
  }

  function layerBadgeClass(layer) {
    if (layer === "builtin") return "badge-info";
    if (layer === "core") return "badge-info";
    if (layer === "platform") return "badge-ok";
    return "badge-warn";
  }

  function formatCountsShort(c) {
    const labels = isEn()
      ? { fn: "fn", rec: "rec", ch: "ch", iface: "iface", ty: "type", const: "const" }
      : { fn: "函数", rec: "记录", ch: "选择", iface: "接口", ty: "类型", const: "常量" };
    const out = [];
    if (c.fn) out.push(c.fn + " " + labels.fn);
    if (c.rec) out.push(c.rec + " " + labels.rec);
    if (c.ch) out.push(c.ch + " " + labels.ch);
    if (c.iface) out.push(c.iface + " " + labels.iface);
    if (c.ty) out.push(c.ty + " " + labels.ty);
    if (c.const) out.push(c.const + " " + labels.const);
    return out.join(" · ") || t("0 项", "0 items");
  }

  function bindModuleLinks(rootEl) {
    rootEl.querySelectorAll("[data-open-mod]").forEach(function (a) {
      a.addEventListener("click", function (ev) {
        if (ev.metaKey || ev.ctrlKey || ev.shiftKey) return;
        ev.preventDefault();
        const m = a.getAttribute("data-open-mod");
        closeDrawer();
        openModule(m, "", false);
      });
    });
  }

  function renderOverview() {
    if (!state.index) return;
    state.activeModule = null;
    document.title = t("API 文档 — X 语言标准库与内建函数", "API Reference — X Language Builtins & Stdlib");
    renderSidebar();

    const s = state.index.stats;
    const featured = FEATURED_MODULES.map(function (name) {
      return state.modulesByName.get(name);
    }).filter(Boolean);

    const catCards = state.index.categories.map(function (cat) {
      const mods = state.index.modules.filter(function (m) { return m.category === cat.id; });
      const preview = mods.slice(0, 6).map(function (m) {
        return '<a class="api-chip-link" href="/api/?m=' + encodeURIComponent(m.name) + '" data-open-mod="' + esc(m.name) + '">' + esc(m.name) + "</a>";
      }).join("");
      const extra = mods.length > 6 ? '<span class="api-chip-more">+' + (mods.length - 6) + "</span>" : "";
      return (
        '<div class="api-cat-card">' +
        '<div class="api-cat-card-head"><code>' + esc(cat.id) + '</code><span class="badge ' + layerBadgeClass(cat.layer) + '">' + cat.count + "</span></div>" +
        (isEn() ? "" : '<div class="api-cat-card-zh">' + esc(categoryLabel(cat.id)) + "</div>") +
        '<div class="api-chip-row">' + preview + extra + "</div>" +
        "</div>"
      );
    }).join("");

    elContent.innerHTML =
      '<div class="api-hero">' +
      '<span class="section-eyebrow">API Reference</span>' +
      '<h1 class="api-title">' + esc(t("X 语言标准库与内建函数 API 文档", "X Builtins & Standard Library API Reference")) + "</h1>" +
      '<p class="api-lead">' +
      esc(
        t(
          "直接由仓库 stdlib/ 源码（455 个模块）与编译器内建定义自动提取生成。支持按层级浏览、全局符号搜索（快捷键 /）、签名高亮与 GitHub 源码行号跳转。",
          "Automatically generated from all 455 stdlib/ modules and compiler builtins. Browse by layer, press / to search every symbol, inspect syntax-highlighted signatures, and jump to GitHub source lines."
        )
      ) +
      "</p>" +
      '<div class="api-stats">' +
      '<div class="stat-card"><div class="stat-value">' + s.modules + '</div><div class="stat-label">' + esc(t("模块总数", "Modules")) + '</div><div class="stat-sub">' + esc(t(s.stdlib_modules + " stdlib + 内建", s.stdlib_modules + " stdlib + builtins")) + "</div></div>" +
      '<div class="stat-card"><div class="stat-value">' + s.functions.toLocaleString() + '</div><div class="stat-label">' + esc(t("函数", "Functions")) + "</div></div>" +
      '<div class="stat-card"><div class="stat-value">' + (s.records + s.choices + s.interfaces + s.types).toLocaleString() + '</div><div class="stat-label">' + esc(t("类型声明", "Types")) + '</div><div class="stat-sub">' + s.records.toLocaleString() + esc(t(" 记录 · ", " rec · ")) + s.choices + esc(t(" 选择 · ", " ch · ")) + s.interfaces + esc(t(" 接口", " iface")) + "</div></div>" +
      '<div class="stat-card"><div class="stat-value">' + s.constants.toLocaleString() + '</div><div class="stat-label">' + esc(t("常量", "Constants")) + "</div>" +
      (s.documented ? '<div class="stat-sub">' + esc(t("含注释 " + s.documented.toLocaleString() + " 项", s.documented.toLocaleString() + " documented")) + "</div>" : "") +
      "</div>" +
      "</div>" +
      "</div>" +
      '<h2 class="api-section-title">' + esc(t("常用模块快速入口", "Popular Modules")) + "</h2>" +
      '<div class="api-mod-grid">' +
      featured.map(function (m) {
        return (
          '<a class="api-mod-card" href="/api/?m=' + encodeURIComponent(m.name) + '" data-open-mod="' + esc(m.name) + '">' +
          '<div class="api-mod-card-head"><code>' + esc(m.name) + '</code><span class="badge ' + layerBadgeClass(m.layer) + '">' + esc(categoryLabel(m.category)) + "</span></div>" +
          "<p>" + esc(localizedSummary(m)) + "</p>" +
          '<div class="api-mod-card-meta">' + formatCountsShort(m.counts) + "</div>" +
          "</a>"
        );
      }).join("") +
      "</div>" +
      '<h2 class="api-section-title">' + esc(t("全部分类目录", "All Categories")) + "</h2>" +
      '<div class="api-cat-grid">' + catCards + "</div>";

    bindModuleLinks(elContent);
  }

  function loadModule(name) {
    if (state.moduleCache.has(name)) {
      return Promise.resolve(state.moduleCache.get(name));
    }
    return fetch("/api/data/m/" + encodeURIComponent(name) + ".json?v=20261229g")
      .then(function (res) {
        if (!res.ok) throw new Error(t("未找到模块：", "Module not found: ") + name);
        return res.json();
      })
      .then(function (data) {
        state.moduleCache.set(name, data);
        return data;
      });
  }

  function openModule(name, targetSym, replaceHistory) {
    state.activeModule = name;
    state.activeKind = "all";
    state.modFilter = "";
    state.renderLimit = PAGE_SIZE;
    setRoute(name, targetSym || "", Boolean(replaceHistory));
    renderSidebar();

    elContent.innerHTML = '<div class="api-loading">' + esc(t("正在加载模块 " + name + "…", "Loading module " + name + "…")) + "</div>";

    loadModule(name)
      .then(function (mod) {
        if (state.activeModule !== name) return;
        document.title = mod.name + " — " + t("X API 文档", "X API Reference");

        // Auto-reveal internal toggle and expand limit if jumping to a specific symbol
        if (targetSym) {
          const idx = mod.items.findIndex(function (it) {
            return it.name === targetSym || it.qualified === targetSym;
          });
          if (idx >= 0) {
            if (mod.items[idx].internal) state.showInternal = true;
            if (idx >= state.renderLimit) state.renderLimit = idx + 50;
          }
        }

        renderModuleView(mod, targetSym);
      })
      .catch(function (err) {
        elContent.innerHTML =
          '<div class="api-empty"><h2>' + esc(err.message) + '</h2><p><a class="btn btn-secondary btn-sm" href="/api/" id="api-err-home">' +
          esc(t("返回 API 总览", "Back to API Overview")) +
          "</a></p></div>";
        const btn = document.getElementById("api-err-home");
        if (btn) btn.addEventListener("click", function (ev) {
          ev.preventDefault();
          setRoute("", "", false);
          renderOverview();
        });
      });
  }

  function getFilteredItems(mod) {
    const q = state.modFilter.trim().toLowerCase();
    return mod.items.filter(function (it) {
      if (!state.showInternal && it.internal) return false;
      if (state.activeKind !== "all") {
        if (state.activeKind === "type") {
          if (it.kind !== "newtype" && it.kind !== "alias") return false;
        } else if (it.kind !== state.activeKind) {
          return false;
        }
      }
      if (q) {
        return (
          it.name.toLowerCase().includes(q) ||
          it.qualified.toLowerCase().includes(q) ||
          it.sig.toLowerCase().includes(q) ||
          (it.doc && it.doc.toLowerCase().includes(q)) ||
          (it.doc_zh && it.doc_zh.toLowerCase().includes(q))
        );
      }
      return true;
    });
  }

  function renderItemsList(mod, targetSym) {
    const listEl = document.getElementById("api-items-list");
    const countEl = document.getElementById("api-items-count");
    if (!listEl) return;

    const filtered = getFilteredItems(mod);
    if (countEl) {
      countEl.textContent = t(
        "共 " + filtered.length + " 项",
        filtered.length + " items"
      );
    }

    if (filtered.length === 0) {
      listEl.innerHTML = '<div class="api-empty">' + esc(t("当前筛选条件下没有匹配项。", "No items match the current filter.")) + "</div>";
      return;
    }

    const slice = filtered.slice(0, state.renderLimit);
    const html = slice.map(function (it) {
      const km = KIND_META[it.kind] || KIND_META.function;
      const anchor = it.name;
      const lineUrl = mod.source_url.includes("#")
        ? mod.source_url
        : mod.source_url + "#L" + it.line;
      const highlight = targetSym && (it.name === targetSym || it.qualified === targetSym);
      const srcTag = it.doc_ref
        ? '<div class="api-doc-src api-src-' + esc(it.doc_src || "x") + '">' +
          esc(t("注释来源：", "Doc from ")) + esc(it.doc_ref) +
          "</div>"
        : "";
      const itemDoc = localizedDoc(it);
      const docHtml = itemDoc
        ? '<div class="api-item-doc api-doc-rich">' + srcTag + renderDoc(itemDoc, mod.name, false) + "</div>"
        : "";
      const refsHtml =
        it.refs && it.refs.length > 0
          ? '<div class="api-item-refs"><span class="api-refs-label">' +
            esc(t("对应来源：", "Mapped from ")) +
            "</span>" +
            it.refs.map(function (r) {
              const cls = r.startsWith("Go") ? "r-go" : r.startsWith("Rust") ? "r-rust" : r.startsWith("Zig") ? "r-zig" : "r-c23";
              return '<span class="api-ref-pill ' + cls + '">' + esc(r) + "</span>";
            }).join("") +
            "</div>"
          : "";
      const internalBadge = it.internal ? '<span class="badge api-internal-badge">internal</span>' : "";
      const privBadge = mod.has_exports && !it.exported ? '<span class="badge api-internal-badge">private</span>' : "";

      return (
        '<article class="api-item' + (highlight ? " target-hit" : "") + '" id="' + esc(anchor) + '">' +
        '<div class="api-item-head">' +
        '<div class="api-item-title">' +
        '<span class="api-kind-badge ' + km.cls + '">' + km.short + "</span>" +
        '<a class="api-item-name" href="/api/?m=' + encodeURIComponent(mod.name) + "#" + encodeURIComponent(anchor) + '"><code>' + esc(it.qualified) + "</code></a>" +
        (it.qualified !== it.name ? '<span class="api-item-raw">' + esc(it.name) + "</span>" : "") +
        internalBadge +
        privBadge +
        "</div>" +
        '<div class="api-item-actions">' +
        '<button class="api-mini-btn" type="button" data-copy-link="' + esc(mod.name + "#" + anchor) + '">#</button>' +
        '<a class="api-mini-btn" href="' + esc(lineUrl) + '" target="_blank" rel="noopener noreferrer">L' + it.line + " ↗</a>" +
        "</div>" +
        "</div>" +
        '<pre class="api-item-sig"><code>' + highlightSig(it.sig) + "</code></pre>" +
        docHtml +
        refsHtml +
        "</article>"
      );
    }).join("");

    let moreHtml = "";
    if (filtered.length > slice.length) {
      const rem = filtered.length - slice.length;
      moreHtml =
        '<div class="api-load-more-wrap">' +
        '<button class="btn btn-secondary" type="button" id="api-load-more">' +
        esc(t("加载更多（剩余 " + rem + " 项）", "Load more (" + rem + " remaining)")) +
        "</button></div>";
    }

    listEl.innerHTML = html + moreHtml;

    listEl.querySelectorAll("[data-copy-link]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        const val = btn.getAttribute("data-copy-link");
        const parts = val.split("#");
        const fullUrl = window.location.origin + "/api/?m=" + encodeURIComponent(parts[0]) + "#" + encodeURIComponent(parts[1]);
        copyText(fullUrl, btn);
      });
    });

    const moreBtn = document.getElementById("api-load-more");
    if (moreBtn) {
      moreBtn.addEventListener("click", function () {
        state.renderLimit += PAGE_SIZE;
        renderItemsList(mod, "");
      });
    }

    if (targetSym) {
      const targetEl = document.getElementById(targetSym);
      if (targetEl) {
        setTimeout(function () {
          const top = targetEl.getBoundingClientRect().top + window.scrollY - 96;
          window.scrollTo({ top: Math.max(0, top), behavior: "instant" });
        }, 0);
      }
    }
  }

  function renderModuleView(mod, targetSym) {
    document.title = mod.name + " — " + t("X API 文档", "X API Reference");
    const c = mod.counts;
    const isBuiltin = mod.layer === "builtin";
    const importCmd = isBuiltin
      ? t("// 内建模块，无需 import", "// always available (no import required)")
      : "import " + mod.name;

    const importsHtml =
      mod.imports && mod.imports.length > 0
        ? '<div class="api-imports"><span>' + esc(t("依赖模块：", "Imports: ")) + "</span>" +
          mod.imports.map(function (imp) {
            return '<a class="api-chip-link" href="/api/?m=' + encodeURIComponent(imp) + '" data-open-mod="' + esc(imp) + '">' + esc(imp) + "</a>";
          }).join("") +
          "</div>"
        : "";

    const moduleDoc = localizedDoc(mod);
    const docRendered = moduleDoc ? renderDoc(moduleDoc, mod.name, true) : "";
    const docHtml =
      (!isEn() && mod.summary_zh && !docRendered
        ? '<p class="api-mod-summary">' + esc(mod.summary_zh) + "</p>"
        : "") +
      (docRendered ? '<div class="api-mod-doc api-doc-rich">' + docRendered + "</div>" : "");

    const pills = [
      { id: "all", label: t("全部", "All"), count: mod.items.length },
      { id: "function", label: t("函数", "Functions"), count: c.fn },
      { id: "record", label: t("记录", "Records"), count: c.rec },
      { id: "choice", label: t("选择", "Choices"), count: c.ch },
      { id: "interface", label: t("接口", "Interfaces"), count: c.iface },
      { id: "type", label: t("类型", "Types"), count: c.ty },
      { id: "constant", label: t("常量", "Constants"), count: c.const },
    ].filter(function (p) { return p.id === "all" || p.count > 0; });

    const internalCount = mod.items.filter(function (it) { return it.internal; }).length;

    elContent.innerHTML =
      '<div class="api-breadcrumb">' +
      '<a href="/api/" id="api-ov-link">' + esc(t("API 总览", "API Overview")) + "</a>" +
      " <span>/</span> <span>" + esc(categoryLabel(mod.category)) + "</span>" +
      " <span>/</span> <strong>" + esc(mod.name) + "</strong>" +
      "</div>" +
      '<div class="api-mod-header">' +
      "<div>" +
      '<div class="api-mod-title-row"><h1 class="api-title">module ' + esc(mod.name) + '</h1><span class="badge ' + layerBadgeClass(mod.layer) + '">' + esc(categoryLabel(mod.category)) + "</span></div>" +
      '<p class="api-mod-path"><code>' + esc(mod.path) + "</code>" + (mod.lines ? " · " + mod.lines.toLocaleString() + t(" 行", " lines") : "") + "</p>" +
      "</div>" +
      '<div class="api-mod-actions">' +
      '<button class="btn btn-secondary btn-sm" type="button" id="api-copy-import">' + esc(importCmd) + "</button>" +
      '<a class="btn btn-secondary btn-sm" href="' + esc(mod.source_url) + '" target="_blank" rel="noopener noreferrer">' + esc(t("查看源码 ↗", "Source ↗")) + "</a>" +
      "</div>" +
      "</div>" +
      importsHtml +
      docHtml +
      '<div class="api-toolbar">' +
      '<div class="api-kind-pills" id="api-kind-pills">' +
      pills.map(function (p) {
        return (
          '<button class="tab-btn' + (state.activeKind === p.id ? " active" : "") + '" type="button" data-kind="' + p.id + '">' +
          esc(p.label) + " <small>(" + p.count + ")</small></button>"
        );
      }).join("") +
      "</div>" +
      '<div class="api-toolbar-right">' +
      '<input id="api-mod-filter" class="api-mod-filter" type="search" value="' + esc(state.modFilter) + '" placeholder="' + esc(t("在当前模块中筛选…", "Filter in module…")) + '">' +
      (internalCount > 0
        ? '<label class="api-check"><input type="checkbox" id="api-show-internal"' + (state.showInternal ? " checked" : "") + "> <span>" + esc(t("显示内部 (" + internalCount + ")", "Internal (" + internalCount + ")")) + "</span></label>"
        : "") +
      '<span class="api-items-count" id="api-items-count"></span>' +
      "</div>" +
      "</div>" +
      '<div id="api-items-list" class="api-items-list"></div>';

    bindModuleLinks(elContent);

    const ovLink = document.getElementById("api-ov-link");
    if (ovLink) {
      ovLink.addEventListener("click", function (ev) {
        ev.preventDefault();
        state.query = "";
        if (elSearch) elSearch.value = "";
        setRoute("", "", false);
        renderOverview();
      });
    }

    const copyImp = document.getElementById("api-copy-import");
    if (copyImp) {
      copyImp.addEventListener("click", function () {
        copyText(importCmd, copyImp);
      });
    }

    elContent.querySelectorAll("#api-kind-pills [data-kind]").forEach(function (btn) {
      btn.addEventListener("click", function () {
        state.activeKind = btn.getAttribute("data-kind");
        state.renderLimit = PAGE_SIZE;
        elContent.querySelectorAll("#api-kind-pills [data-kind]").forEach(function (b) {
          b.classList.toggle("active", b === btn);
        });
        renderItemsList(mod, "");
      });
    });

    const filterInput = document.getElementById("api-mod-filter");
    if (filterInput) {
      filterInput.addEventListener("input", function () {
        state.modFilter = filterInput.value;
        state.renderLimit = PAGE_SIZE;
        renderItemsList(mod, "");
      });
    }

    const internalCheck = document.getElementById("api-show-internal");
    if (internalCheck) {
      internalCheck.addEventListener("change", function () {
        state.showInternal = internalCheck.checked;
        state.renderLimit = PAGE_SIZE;
        renderItemsList(mod, "");
      });
    }

    renderItemsList(mod, targetSym);
  }

  function bindGlobalEvents() {
    if (elSidebarToggle && elSidebar) {
      elSidebarToggle.addEventListener("click", function () {
        const open = elSidebar.classList.toggle("open");
        if (elBackdrop) elBackdrop.classList.toggle("show", open);
      });
    }
    if (elBackdrop) {
      elBackdrop.addEventListener("click", closeDrawer);
    }

    if (elLayerTabs) {
      elLayerTabs.querySelectorAll("[data-layer]").forEach(function (btn) {
        btn.addEventListener("click", function () {
          state.layer = btn.getAttribute("data-layer");
          elLayerTabs.querySelectorAll("[data-layer]").forEach(function (b) {
            b.classList.toggle("active", b === btn);
          });
          renderSidebar();
        });
      });
    }

    let searchTimer = null;
    if (elSearch) {
      elSearch.addEventListener("input", function () {
        state.query = elSearch.value;
        renderSidebar();
        clearTimeout(searchTimer);
        searchTimer = setTimeout(renderGlobalSearch, 140);
      });
    }

    // Keyboard shortcut `/` focuses global search
    document.addEventListener("keydown", function (ev) {
      if (ev.key === "/" && document.activeElement !== elSearch && !["INPUT", "TEXTAREA"].includes(document.activeElement.tagName)) {
        ev.preventDefault();
        if (elSearch) elSearch.focus();
      } else if (ev.key === "Escape") {
        closeDrawer();
      }
    });

    // Re-render the current view whenever the site language changes
    // (manual toggle, system language change, or another tab).
    document.addEventListener("xlang:langchange", function () {
      updateSearchPlaceholder();
      renderSidebar();
      if (state.query.trim()) {
        renderGlobalSearch();
      } else if (state.activeModule) {
        const modName = state.activeModule;
        if (state.moduleCache.has(modName)) {
          renderModuleView(state.moduleCache.get(modName), "");
        } else {
          loadModule(modName)
            .then(function (mod) {
              if (state.activeModule === modName) renderModuleView(mod, "");
            })
            .catch(function () {});
        }
      } else {
        renderOverview();
      }
    });

    window.addEventListener("popstate", function () {
      const route = parseRoute();
      if (route.mod) openModule(route.mod, route.sym, true);
      else renderOverview();
    });
  }

  function init() {
    updateSearchPlaceholder();
    bindGlobalEvents();

    fetch("/api/data/modules.json?v=20261229g")
      .then(function (res) {
        if (!res.ok) throw new Error("Failed to load /api/data/modules.json");
        return res.json();
      })
      .then(function (data) {
        state.index = data;
        for (const m of data.modules) {
          state.modulesByName.set(m.name, m);
        }
        renderSidebar();
        const route = parseRoute();
        if (route.mod && state.modulesByName.has(route.mod)) {
          openModule(route.mod, route.sym, true);
        } else {
          renderOverview();
        }
        setTimeout(function () { ensureSearchIndex().catch(function () {}); }, 300);
      })
      .catch(function (err) {
        elContent.innerHTML = '<div class="api-empty"><h2>' + esc(t("无法加载 API 索引", "Unable to load API index")) + "</h2><p>" + esc(err.message) + "</p></div>";
      });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
