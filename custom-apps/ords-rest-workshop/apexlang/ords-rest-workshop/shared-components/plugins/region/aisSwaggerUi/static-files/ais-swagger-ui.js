/*!
 * Swagger UI region plug-in (static ID AIS_SWAGGER_UI) for Oracle APEX.
 * Shows an OpenAPI 3 or Swagger 2.0 description with Swagger UI and, when allowed, sends test requests.
 * Needs swagger-ui-bundle.js, which the plug-in loads before this file.
 *
 * Region JavaScript interface, for region static ID "swagger":
 *   apex.region("swagger").refresh()             reloads the API description from the region's API Source
 *   apex.region("swagger").load(spec, options)   shows spec (object or JSON text); options: see load()
 *   apex.region("swagger").clear(text)           removes the documentation and shows text
 *   apex.region("swagger").getUi()               the Swagger UI instance, or null
 *   apex.region("swagger").getSpec()             a copy of the description shown, or null
 *   apex.region("swagger").mountElement          the element Swagger UI renders into
 * Events, fired on the region element: aisswaggeruiloaded, aisswaggeruifailed (data: {message}).
 */
window.aisSwaggerUi = window.aisSwaggerUi || (function () {
    "use strict";

    // Swagger UI method names that can be sent. TRACE is never sent.
    var SUBMIT_METHODS = ["get", "put", "post", "delete", "options", "head", "patch"],
        // Methods that may change data; confirmed first when Confirm Changing Requests is on.
        CHANGING_METHODS = ["POST", "PUT", "PATCH", "DELETE"],
        // Swagger UI display options that settings, the Options Source and load() may set.
        DISPLAY_KEYS = ["docExpansion", "defaultModelsExpandDepth", "defaultModelExpandDepth", "filter",
            "displayRequestDuration", "showExtensions", "showCommonExtensions", "tryItOutEnabled",
            "displayOperationId", "maxDisplayedTags", "syntaxHighlight"],
        TOKEN_PATTERN = /^[A-Za-z0-9\-._~+/]+=*$/,
        guardInstalled = false;

    function lower(value) { return String(value).toLowerCase(); }

    function copy(value) { return JSON.parse(JSON.stringify(value)); }

    function pick(target, source, keys) {
        if (!source) { return target; }
        keys.forEach(function (key) {
            if (Object.prototype.hasOwnProperty.call(source, key)) { target[key] = source[key]; }
        });
        return target;
    }

    // Swagger UI buttons have no type attribute. Inside the APEX page form they would submit the page
    // on every click, so submits that start inside a Swagger UI region are cancelled.
    function installSubmitGuard() {
        if (guardInstalled) { return; }
        guardInstalled = true;
        document.addEventListener("submit", function (event) {
            var regions = document.querySelectorAll(".ais-swagger-ui"), i;
            for (i = 0; i < regions.length; i++) {
                if ((event.submitter && regions[i].contains(event.submitter)) || regions[i].contains(document.activeElement)) {
                    event.preventDefault();
                    event.stopImmediatePropagation();
                    return;
                }
            }
        }, true);
    }

    // Swagger UI downloads external $ref targets by itself; they are refused unless allowed.
    function checkReferences(node) {
        if (!node || typeof node !== "object") { return; }
        Object.keys(node).forEach(function (key) {
            var value = node[key];
            if (key === "$ref" && typeof value === "string" && value.charAt(0) !== "#") {
                throw new Error("The API description refers to an external document (" + value + "). External references are not allowed in this region.");
            }
            checkReferences(value);
        });
    }

    function serverBase(serverUrl) {
        return new URL(serverUrl, window.location.href);
    }

    // Points every operation of the description at the Server URL.
    function lockServer(spec, serverUrl) {
        var base = serverBase(serverUrl);
        if (spec.openapi) {
            spec.servers = [{ url: base.href }];
            Object.keys(spec.paths || {}).forEach(function (path) {
                var item = spec.paths[path];
                if (!item || typeof item !== "object") { return; }
                delete item.servers;
                SUBMIT_METHODS.concat(["trace"]).forEach(function (method) {
                    if (item[method]) { delete item[method].servers; }
                });
            });
        } else {
            spec.schemes = [base.protocol.replace(":", "")];
            spec.host = base.host;
            spec.basePath = base.pathname.replace(/\/$/, "") || "/";
        }
    }

    // ORDS behind a proxy that ends HTTPS writes http:// servers into its documents. When no Server URL is set,
    // an http:// server on a host that is known to use HTTPS (the host the description was loaded from over
    // HTTPS, or the page's own host on an HTTPS page) is changed to https://. Other hosts are left alone.
    function upgradeServers(spec, loadedFrom) {
        var secure = [];
        [loadedFrom, window.location.href].forEach(function (address) {
            try {
                var u = address ? new URL(address) : null;
                if (u && u.protocol === "https:") { secure.push(u.hostname.toLowerCase()); }
            } catch (e) { /* not an absolute address */ }
        });
        if (!secure.length) { return; }
        function upgrade(url) {
            var m = typeof url === "string" ? /^http:\/\/([^\/:?#]+)(:80)?(?=[\/?#]|$)/i.exec(url) : null;
            return m && secure.indexOf(m[1].toLowerCase()) >= 0 ? "https://" + m[1] + url.slice(m[0].length) : url;
        }
        function servers(list) {
            (list || []).forEach(function (server) { if (server && server.url) { server.url = upgrade(server.url); } });
        }
        if (spec.openapi) {
            servers(spec.servers);
            Object.keys(spec.paths || {}).forEach(function (path) {
                var item = spec.paths[path];
                if (!item || typeof item !== "object") { return; }
                servers(item.servers);
                SUBMIT_METHODS.concat(["trace"]).forEach(function (method) { if (item[method]) { servers(item[method].servers); } });
            });
        } else if (spec.host && secure.indexOf(String(spec.host).split(":")[0].toLowerCase()) >= 0
                   && Array.isArray(spec.schemes) && spec.schemes.indexOf("https") < 0) {
            spec.schemes = ["https"];
        }
    }

    // True when url is the Server URL or below it, on the same origin, without encoded separators.
    function insideServer(url, serverUrl) {
        var base = serverBase(serverUrl),
            prefix = base.pathname.replace(/\/?$/, "/");
        if (url.origin !== base.origin) { return false; }
        if (/%(?:2f|5c|25)/i.test(url.pathname) || decodeURIComponent(url.pathname).indexOf("\\") >= 0) { return false; }
        return url.pathname === prefix.slice(0, -1) || url.pathname.indexOf(prefix) === 0;
    }

    // Fills &ITEM. references to page items with their current values. The server already replaced every other
    // substitution. Returns { text, items, missing }: missing names the first referenced item that is empty.
    function resolveText(template) {
        var items = [], missing = null, text;
        if (!template) { return { text: template, items: items, missing: null }; }
        text = template.replace(/&([A-Za-z0-9_$#]+)\./g, function (token, name) {
            var item = apex.item(name.toUpperCase()), value;
            if (!item || !item.node) { return token; }
            items.push(name.toUpperCase());
            value = item.getValue();
            if (value === null || value === undefined || String(value).trim() === "") {
                if (!missing) { missing = name.toUpperCase(); }
                return "";
            }
            return String(value).trim();
        });
        return { text: text, items: items, missing: missing };
    }

    function confirmRequest(text) {
        return new Promise(function (resolve) { apex.message.confirm(text, resolve); });
    }

    function init(config, initFunction) {
        var mount = document.getElementById(config.mountId),
            ui = null,
            shownSpec = null,
            loadedFrom = null,
            loadOptions = null,
            generation = 0;

        if (!mount) { return; }
        installSubmitGuard();

        function regionElement() {
            return document.getElementById(config.regionId) || mount;
        }

        function showMessage(text, isError) {
            var paragraph = document.createElement("p");
            ui = null;
            shownSpec = null;
            mount.replaceChildren();
            paragraph.className = "ais-swagger-ui-message" + (isError ? " ais-swagger-ui-message--error" : "");
            paragraph.textContent = text;
            mount.appendChild(paragraph);
        }

        function fail(error) {
            var text = (error && error.message) || String(error);
            showMessage(text, true);
            apex.event.trigger(regionElement(), "aisswaggeruifailed", { message: text });
        }

        // Runs for every request Swagger UI sends (Execute in Try it out).
        // The Server URL, with page item references filled in now.
        function serverUrl() {
            var r = resolveText(config.serverUrl);
            return r.missing ? null : r.text;
        }

        async function guard(request, customInterceptor) {
            var method = String(request.method || "GET").toUpperCase(),
                server = serverUrl(),
                url = new URL(request.url, window.location.href),
                headers,
                token;
            if (request.loadSpec) { return request; }
            if (!config.tryItOut) { throw new Error("Sending requests is not allowed in this region."); }
            if (server && !insideServer(url, server)) {
                throw new Error("The request is outside the allowed server URL.");
            }
            if (config.confirmChanging && CHANGING_METHODS.indexOf(method) >= 0) {
                if (!await confirmRequest(config.confirmMessage.replace("%0", method).replace("%1", url.pathname))) {
                    throw new Error("Request cancelled.");
                }
            }
            headers = new Headers(request.headers || {});
            if (config.bearerItem) {
                token = apex.item(config.bearerItem).getValue();
                if (token) {
                    if (!TOKEN_PATTERN.test(token)) { throw new Error("The bearer token is not valid."); }
                    headers.set("Authorization", "Bearer " + token);
                }
            }
            request.headers = Object.fromEntries(headers);
            if (customInterceptor) { request = (await customInterceptor(request)) || request; }
            // Applied last, so a custom interceptor cannot turn cookies back on.
            headers = new Headers(request.headers || {});
            headers.delete("cookie");
            headers.delete("proxy-authorization");
            request.headers = Object.fromEntries(headers);
            request.credentials = config.sendCookies ? "include" : "omit";
            request.redirect = "error";
            return request;
        }

        function swaggerOptions(spec) {
            var options = {
                    spec: spec,
                    domNode: mount,
                    presets: [SwaggerUIBundle.presets.apis],
                    layout: "BaseLayout",
                    deepLinking: false,
                    validatorUrl: null,
                    queryConfigEnabled: false,
                    persistAuthorization: false,
                    withCredentials: !!config.sendCookies,
                    showMutatedRequest: false,
                    docExpansion: "list",
                    defaultModelsExpandDepth: 1,
                    filter: false,
                    displayRequestDuration: true,
                    tryItOutEnabled: false,
                    supportedSubmitMethods: config.tryItOut ? SUBMIT_METHODS.slice() : []
                },
                allowed,
                requestInterceptor,
                responseInterceptor,
                onComplete,
                extra = loadOptions || {};

            pick(options, config.display, DISPLAY_KEYS);
            // Initialization JavaScript Code of the region: function (options) { ...; return options; }
            if (initFunction) { options = initFunction(options) || options; }
            pick(options, extra, DISPLAY_KEYS);
            // The region setting is the upper limit: load() can only narrow the methods that can be sent.
            allowed = config.tryItOut ? (options.supportedSubmitMethods || SUBMIT_METHODS).map(lower) : [];
            if (Array.isArray(extra.supportedSubmitMethods)) {
                allowed = allowed.filter(function (m) { return extra.supportedSubmitMethods.map(lower).indexOf(m) >= 0; });
            }
            options.supportedSubmitMethods = allowed.filter(function (m) { return SUBMIT_METHODS.indexOf(m) >= 0; });
            options.spec = spec;
            options.domNode = mount;
            delete options.url;
            delete options.urls;
            delete options.dom_id;

            requestInterceptor = extra.requestInterceptor || options.requestInterceptor;
            responseInterceptor = extra.responseInterceptor || options.responseInterceptor;
            onComplete = options.onComplete;
            options.requestInterceptor = function (request) { return guard(request, requestInterceptor); };
            options.responseInterceptor = function (response) {
                return responseInterceptor ? (responseInterceptor(response) || response) : response;
            };
            options.onComplete = function () {
                if (onComplete) { onComplete.apply(this, arguments); }
                apex.event.trigger(regionElement(), "aisswaggeruiloaded", {});
            };
            return options;
        }

        // Shows an API description. spec: object or JSON text; null or empty shows the No API message.
        // options: requestInterceptor, responseInterceptor, supportedSubmitMethods (can only narrow the
        // region setting) and the display keys listed in DISPLAY_KEYS.
        function load(spec, options) {
            var description;
            generation++;
            loadOptions = options || null;
            try {
                description = (typeof spec === "string") ? (spec.trim() ? JSON.parse(spec) : null) : (spec ? copy(spec) : null);
                if (!description) { showMessage(config.noSpecMessage); return; }
                if (typeof description !== "object" || (!description.openapi && description.swagger !== "2.0")) {
                    throw new Error("Unsupported API description: expected OpenAPI 3 or Swagger 2.0 JSON.");
                }
                if (!config.allowExternalRefs) { checkReferences(description); }
                if (serverUrl()) { lockServer(description, serverUrl()); } else { upgradeServers(description, loadedFrom); }
                mount.replaceChildren();
                shownSpec = description;
                ui = SwaggerUIBundle(swaggerOptions(description));
            } catch (error) {
                fail(error);
            }
        }

        // Loads the API description from the region's API Source.
        function refresh() {
            var current = ++generation;
            loadedFrom = null;
            function show(spec) { if (current === generation) { load(spec, loadOptions); } }
            function failed(error) { if (current === generation) { fail(error); } }

            if (config.source === "url") {
                var url = resolveText(config.url), address;
                if (!url.text || url.missing) { showMessage(config.noSpecMessage); return; }
                address = new URL(url.text, document.baseURI).href;
                loadedFrom = address;
                fetch(address, { credentials: "same-origin", headers: { Accept: "application/json" } })
                    .then(function (response) {
                        if (!response.ok) { throw new Error("The API description could not be loaded from " + address + " (HTTP " + response.status + ")."); }
                        return response.json().catch(function () {
                            throw new Error("The address " + address + " did not return JSON. Check that it is the API's OpenAPI document.");
                        });
                    })
                    .then(show, failed);
            } else if (config.source === "item") {
                show(apex.item(config.item).getValue());
            } else if (config.source === "plsql") {
                apex.server.plugin(config.ajaxId, { pageItems: config.itemsToSubmit || undefined },
                    { dataType: "json", loadingIndicator: mount, loadingIndicatorPosition: "centered" })
                    .done(show)
                    .fail(function (xhr, status, error) {
                        failed(new Error("The API description could not be loaded" + (error ? " (" + error + ")." : ".")));
                    });
            } else if (shownSpec) {
                show(shownSpec);
            } else {
                showMessage(config.noSpecMessage);
            }
        }

        apex.region.create(config.regionId, {
            type: "AisSwaggerUi",
            mountElement: mount,
            refresh: refresh,
            load: load,
            clear: function (text) {
                generation++;
                loadOptions = null;
                showMessage(text == null ? config.noSpecMessage : text);
            },
            getUi: function () { return ui; },
            getSpec: function () { return shownSpec ? copy(shownSpec) : null; }
        });

        // A setting the region needs is missing: show it in the region; load() still works.
        if (config.setupError) {
            fail(new Error(config.setupError));
            return;
        }
        if (config.source === "item" && config.item) {
            apex.jQuery("#" + config.item).on("change", refresh);
        }
        // Reload when a page item used in the URL or the Server URL changes.
        resolveText(config.source === "url" ? config.url : null).items.concat(resolveText(config.serverUrl).items)
            .filter(function (name, i, all) { return all.indexOf(name) === i; })
            .forEach(function (name) { apex.jQuery("#" + name).on("change", refresh); });
        refresh();
    }

    return { init: init, version: "1.0" };
}());
