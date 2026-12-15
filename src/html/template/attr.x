// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/html/template/attr.x
module template

import strings

// attrTypeMap[n] describes the value of the given attribute.
// If an attribute affects (or can mask) the encoding or interpretation of
// other content, or affects the contents, idempotency, or credentials of a
// network message, then the value in this map is contentTypeUnsafe.
// This map is derived from HTML5, specifically
// https://www.w3.org/TR/html5/Overview.html#attributes-1
// as well as "%URI"-typed attributes from
// https://www.w3.org/TR/html4/index/attributes.html
let attr_type_map: {string: ContentType} = {
    "accept": CONTENT_TYPE_PLAIN,
    "accept-charset": CONTENT_TYPE_UNSAFE,
    "action": CONTENT_TYPE_URL,
    "alt": CONTENT_TYPE_PLAIN,
    "archive": CONTENT_TYPE_URL,
    "async": CONTENT_TYPE_UNSAFE,
    "autocomplete": CONTENT_TYPE_PLAIN,
    "autofocus": CONTENT_TYPE_PLAIN,
    "autoplay": CONTENT_TYPE_PLAIN,
    "background": CONTENT_TYPE_URL,
    "border": CONTENT_TYPE_PLAIN,
    "checked": CONTENT_TYPE_PLAIN,
    "cite": CONTENT_TYPE_URL,
    "challenge": CONTENT_TYPE_UNSAFE,
    "charset": CONTENT_TYPE_UNSAFE,
    "class": CONTENT_TYPE_PLAIN,
    "classid": CONTENT_TYPE_URL,
    "codebase": CONTENT_TYPE_URL,
    "cols": CONTENT_TYPE_PLAIN,
    "colspan": CONTENT_TYPE_PLAIN,
    "content": CONTENT_TYPE_UNSAFE,
    "contenteditable": CONTENT_TYPE_PLAIN,
    "contextmenu": CONTENT_TYPE_PLAIN,
    "controls": CONTENT_TYPE_PLAIN,
    "coords": CONTENT_TYPE_PLAIN,
    "crossorigin": CONTENT_TYPE_UNSAFE,
    "data": CONTENT_TYPE_URL,
    "datetime": CONTENT_TYPE_PLAIN,
    "default": CONTENT_TYPE_PLAIN,
    "defer": CONTENT_TYPE_UNSAFE,
    "dir": CONTENT_TYPE_PLAIN,
    "dirname": CONTENT_TYPE_PLAIN,
    "disabled": CONTENT_TYPE_PLAIN,
    "draggable": CONTENT_TYPE_PLAIN,
    "dropzone": CONTENT_TYPE_PLAIN,
    "enctype": CONTENT_TYPE_UNSAFE,
    "for": CONTENT_TYPE_PLAIN,
    "form": CONTENT_TYPE_UNSAFE,
    "formaction": CONTENT_TYPE_URL,
    "formenctype": CONTENT_TYPE_UNSAFE,
    "formmethod": CONTENT_TYPE_UNSAFE,
    "formnovalidate": CONTENT_TYPE_UNSAFE,
    "formtarget": CONTENT_TYPE_PLAIN,
    "headers": CONTENT_TYPE_PLAIN,
    "height": CONTENT_TYPE_PLAIN,
    "hidden": CONTENT_TYPE_PLAIN,
    "high": CONTENT_TYPE_PLAIN,
    "href": CONTENT_TYPE_URL,
    "hreflang": CONTENT_TYPE_PLAIN,
    "http-equiv": CONTENT_TYPE_UNSAFE,
    "icon": CONTENT_TYPE_URL,
    "id": CONTENT_TYPE_PLAIN,
    "ismap": CONTENT_TYPE_PLAIN,
    "keytype": CONTENT_TYPE_UNSAFE,
    "kind": CONTENT_TYPE_PLAIN,
    "label": CONTENT_TYPE_PLAIN,
    "lang": CONTENT_TYPE_PLAIN,
    "language": CONTENT_TYPE_UNSAFE,
    "list": CONTENT_TYPE_PLAIN,
    "longdesc": CONTENT_TYPE_URL,
    "loop": CONTENT_TYPE_PLAIN,
    "low": CONTENT_TYPE_PLAIN,
    "manifest": CONTENT_TYPE_URL,
    "max": CONTENT_TYPE_PLAIN,
    "maxlength": CONTENT_TYPE_PLAIN,
    "media": CONTENT_TYPE_PLAIN,
    "mediagroup": CONTENT_TYPE_PLAIN,
    "method": CONTENT_TYPE_UNSAFE,
    "min": CONTENT_TYPE_PLAIN,
    "multiple": CONTENT_TYPE_PLAIN,
    "name": CONTENT_TYPE_PLAIN,
    "novalidate": CONTENT_TYPE_UNSAFE,
    "open": CONTENT_TYPE_PLAIN,
    "optimum": CONTENT_TYPE_PLAIN,
    "pattern": CONTENT_TYPE_UNSAFE,
    "placeholder": CONTENT_TYPE_PLAIN,
    "poster": CONTENT_TYPE_URL,
    "profile": CONTENT_TYPE_URL,
    "preload": CONTENT_TYPE_PLAIN,
    "pubdate": CONTENT_TYPE_PLAIN,
    "radiogroup": CONTENT_TYPE_PLAIN,
    "readonly": CONTENT_TYPE_PLAIN,
    "rel": CONTENT_TYPE_UNSAFE,
    "required": CONTENT_TYPE_PLAIN,
    "reversed": CONTENT_TYPE_PLAIN,
    "rows": CONTENT_TYPE_PLAIN,
    "rowspan": CONTENT_TYPE_PLAIN,
    "sandbox": CONTENT_TYPE_UNSAFE,
    "spellcheck": CONTENT_TYPE_PLAIN,
    "scope": CONTENT_TYPE_PLAIN,
    "scoped": CONTENT_TYPE_PLAIN,
    "seamless": CONTENT_TYPE_PLAIN,
    "selected": CONTENT_TYPE_PLAIN,
    "shape": CONTENT_TYPE_PLAIN,
    "size": CONTENT_TYPE_PLAIN,
    "sizes": CONTENT_TYPE_PLAIN,
    "span": CONTENT_TYPE_PLAIN,
    "src": CONTENT_TYPE_URL,
    "srcdoc": CONTENT_TYPE_HTML,
    "srclang": CONTENT_TYPE_PLAIN,
    "srcset": CONTENT_TYPE_SRCSET,
    "start": CONTENT_TYPE_PLAIN,
    "step": CONTENT_TYPE_PLAIN,
    "style": CONTENT_TYPE_CSS,
    "tabindex": CONTENT_TYPE_PLAIN,
    "target": CONTENT_TYPE_PLAIN,
    "title": CONTENT_TYPE_PLAIN,
    "type": CONTENT_TYPE_UNSAFE,
    "usemap": CONTENT_TYPE_URL,
    "value": CONTENT_TYPE_UNSAFE,
    "width": CONTENT_TYPE_PLAIN,
    "wrap": CONTENT_TYPE_PLAIN,
    "xmlns": CONTENT_TYPE_URL,
}

// attr_type returns a conservative (upper-bound on authority) guess at the
// type of the lowercase named attribute.
function attr_type(mutable name: string) -> ContentType {
    if strings::has_prefix(name, "data-") {
        name = name[5..]
    } else {
        {
            let (prefix, short, ok) = strings::cut(name, ":")
            if ok {
                if prefix == "xmlns" {
                    return CONTENT_TYPE_URL
                }
                name = short
            }
        }
    }
    {
        let (t, ok) = attr_type_map[name]
        if ok {
            return t
        }
    }
    if strings::has_prefix(name, "on") {
        return CONTENT_TYPE_JS
    }
    if strings::contains(name, "src") or strings::contains(name, "uri") or strings::contains(name, "url") {
        return CONTENT_TYPE_URL
    }
    return CONTENT_TYPE_PLAIN
}
