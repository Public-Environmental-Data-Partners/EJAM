// This file is included only on deployments that supply a PostHog project key.
window.EJAMUsage = (() => {
  "use strict";
  const eventNames = new Set(("visit_started upload_opened file_chosen upload_received selection_attempted " +
    "sites_available sites_specified start_clicked analysis_stage analysis_finished results_visible results_viewed " +
    "map_used tab_viewed menu_selected button_clicked download_requested download_outcome " +
    "server_error output_error browser_error disconnected reconnected").split(" "));

  // Strip automatic SDK enrichment (including URLs, referrers and initial person
  // properties) as well as any fields added in the PostHog project's settings.
  const fields = new Set(("token distinct_id $device_id $session_id $window_id $lib $lib_version " +
    "$is_identified $process_person_profile app visit_id analysis_id run_number method source " +
    "site_count bytes file_count stage outcome reason fatal kind format control choice " +
    "elapsed_ms upload_to_start_ms upload_to_receipt_ms start_to_visible_ms foreground_ms " +
    "pans zooms feature_clicks").split(" "));
  function beforeSend(event) {
    if (typeof event?.event !== "string" || !(event.event === "$pageview" ||
        (event.event.startsWith("ejam_") && eventNames.has(event.event.slice(5))))) return null;
    const safe = {};
    for (const [key, value] of Object.entries(event.properties || {})) {
      if (fields.has(key) && ["string", "number", "boolean"].includes(typeof value)) safe[key] = value;
    }
    safe.app = "EJAM";
    safe.$geoip_disable = true;
    // Keep pageviews usable in web analytics without sending the launch URL.
    safe.$current_url = location.origin + "/";
    safe.$pathname = "/";
    event.properties = safe;
    delete event.$set;
    delete event.$set_once;
    return event;
  }

  const uploads = {ss_upload_latlon: "latlon", ss_upload_shp: "SHP", ss_upload_fips: "FIPS",
    ss_upload_frs: "FRS", ss_upload_program: "EPA_PROGRAM_up"};
  const selection = {ss_select_naics: "NAICS", ss_select_sic: "SIC", ss_select_mact: "MACT",
    ss_select_program: "EPA_PROGRAM_sel", fipspicker_done_button: "FIPS_PLACE"};
  const menus = {
    ss_choose_method: ["dropdown", "upload", "mapclick"],
    ss_choose_method_drop: ["NAICS", "SIC", "MACT", "FIPS_PLACE", "EPA_PROGRAM"],
    ss_choose_method_upload: ["SHP", "latlon", "FRS", "FIPS", "EPA_PROGRAM"],
    naics_digits_shown: ["basic", "detailed"], add_naics_subcategories: ["TRUE", "FALSE"],
    fileextension: ["pdf", "html"], summ_hist_distn: ["Sites", "People"], summ_hist_data: ["pctile", "raw"]
  };
  const tabs = {
    all_tabs: ["About", "Site Selection", "See Results", "Advanced Settings"],
    results_tabs: ["Community Report", "Details", "Written Report"],
    details_subtabs: ["Site-by-Site Table", "Plot Average Scores", "Plot Full Range of Scores"]
  };
  const buttons = new Set(("back_to_site_sel2 return_to_results show_data_preview mapclick_clear latlon_help " +
    "shp_help fips_help frs_help epa_program_help fipspicker_done_button ui_show_advanced_settings " +
    "ui_hide_advanced_settings").split(" "));
  const downloads = {download_results_spreadsheet: "detailed_excel", download_report_multisite: "community_report",
    download_report_single_site: "single_site_report", download_report_long: "written_report"};

  function start() {
    const visit = Array.from(crypto.getRandomValues(new Uint8Array(16)),
      byte => byte.toString(16).padStart(2, "0")).join("");
    const now = () => performance.now();
    let number = 0, started = 0, rendered = false, foregroundSince = null, stage = "site_selection";
    let unloading = false, disconnected = false, connected = false, report, map;
    let pans = 0, zooms = 0, featureClicks = 0, zoomIntent = -Infinity;
    const opened = {}, receivedFromPicker = {}, attempts = new Set(), specified = new Set(), touched = new Map();
    const displayedTabs = {};
    const available = {};
    const seenAvailable = new Set();
    const queried = new URLSearchParams(location.search);
    const preloaded = queried.has("handoff") || queried.has("fips") || queried.has("shape") ||
      (queried.has("lat") && queried.has("lon"));

    function emit(event, props = {}, run = 0, immediate = false) {
      const data = {...props, app: "EJAM", visit_id: visit};
      if (run > 0) {
        data.run_number = run;
        data.analysis_id = visit + "-" + run;
      }
      try {
        window.posthog.capture(event, data, immediate ? {transport: "sendBeacon", send_instantly: true} : undefined);
      } catch (_) { /* Analytics is optional. */ }
    }
    const capture = (name, props, run, immediate) => emit("ejam_" + name, props, run, immediate);
    const method = () => {
      const group = document.querySelector("input[name='ss_choose_method']:checked")?.value;
      if (group === "mapclick") return group;
      if (!["upload", "dropdown"].includes(group)) return "unknown";
      const id = group === "upload" ? "ss_choose_method_upload" : "ss_choose_method_drop";
      const value = document.getElementById(id)?.value;
      if (!menus[id].includes(value)) return "unknown";
      return value === "EPA_PROGRAM" ? (group === "upload" ? "EPA_PROGRAM_up" : "EPA_PROGRAM_sel") : value;
    };
    function attempt(m) {
      attempts.add(m);
      capture("selection_attempted", {method: m});
    }
    function qualify(m, count, source) {
      // Count once per visit, method and origin, even when a reactive invalidates repeatedly.
      const key = m + "/" + source;
      if (specified.has(key)) return;
      specified.add(key);
      capture("sites_specified", {method: m, site_count: count, source});
    }
    function reportVisible() {
      const marker = report?.querySelector("[data-ejam-report-run]");
      if (!marker || Number(marker.dataset.ejamReportRun) !== number || !number || !onResults() ||
          document.hidden || !report.getClientRects().length) return;
      if (!rendered) {
        rendered = true;
        capture("results_visible", {start_to_visible_ms: Math.round(now() - started)}, number);
      }
    }
    function onResults() {
      return document.querySelector("#all_tabs li.active > a")?.dataset.value === "See Results";
    }
    function flush(immediate = false) {
      if (foregroundSince !== null) {
        const duration = Math.round(now() - foregroundSince);
        foregroundSince = null;
        if (duration > 0) capture("results_viewed", {foreground_ms: duration}, number, immediate);
      }
      if (pans + zooms + featureClicks) {
        capture("map_used", {pans, zooms, feature_clicks: featureClicks}, number, immediate);
        pans = zooms = featureClicks = 0;
      }
    }
    function refresh() {
      reportVisible();
      const visible = rendered && onResults() && !document.hidden && !unloading && !disconnected;
      if (visible && foregroundSince === null) foregroundSince = now();
      if (!visible && foregroundSince !== null) flush(true);
    }
    function attachMap() {
      const next = window.HTMLWidgets?.find("#quick_view_map")?.getMap?.();
      if (!next || next === map) return;
      map = next;
      map.on("dragend", () => { if (number && rendered) pans++; });
      map.on("zoomend", () => {
        if (number && rendered && now() - zoomIntent < 1200) zooms++;
        zoomIntent = -Infinity;
      });
    }
    function setupReport() {
      report = document.getElementById("comm_report_html");
      if (report) new MutationObserver(() => requestAnimationFrame(refresh)).observe(report, {childList: true});
    }
    // Remember the actual control that received a gesture. Shiny also changes
    // inputs at initialization and on server updates. Neither is a menu choice.
    function remember(e) {
      if (!e.isTrusted) return;
      const el = e.target;
      const control = el.closest(".shiny-input-container");
      const id = control?.querySelector("select, .shiny-input-radiogroup, input[type=file]")?.id ||
        el.closest(".shiny-input-radiogroup")?.id;
      if (id && (menus[id] || selection[id])) touched.set(id, now());
      if (el.closest("#quick_view_map")) {
        attachMap();
        if (e.type === "wheel" || e.type === "dblclick" ||
            (e.type === "keydown" && ["+", "=", "-", "Add", "Subtract"].includes(e.key)) ||
            (e.type === "touchstart" && e.touches.length > 1) ||
            (e.type === "pointerdown" && el.closest(".leaflet-control-zoom"))) {
          zoomIntent = now();
        }
      }
    }
    function recent(id) {
      const when = touched.get(id);
      touched.delete(id);
      return when !== undefined && now() - when < 30000;
    }
    for (const type of ["pointerdown", "keydown", "wheel", "dblclick", "touchstart"]) {
      document.addEventListener(type, remember, {capture: true, passive: true});
    }
    document.addEventListener("click", e => {
      const el = e.target;
      const file = el.closest("input[type=file]");
      if (file && uploads[file.id]) {
        const m = uploads[file.id];
        opened[m] = now();
        capture("upload_opened", {method: m});
      }
      const button = el.closest("button, a");
      if (button && buttons.has(button.id)) {
        capture("button_clicked", {control: button.id}, number);
        if (button.id === "fipspicker_done_button") attempt("FIPS_PLACE");
      }
      const link = el.closest("a[data-toggle=tab], a[data-bs-toggle=tab]");
      if (link && e.isTrusted) touched.set("tab:" + link.dataset.value, now());
    }, true);
    document.addEventListener("cancel", e => { delete opened[uploads[e.target.id]]; }, true);
    document.addEventListener("drop", e => {
      const id = e.target.closest(".shiny-input-container")?.querySelector("input[type=file]")?.id;
      if (id) delete opened[uploads[id]];
    }, true);
    document.addEventListener("change", e => {
      const m = uploads[e.target.id];
      if (m && e.target.files?.length) {
        capture("file_chosen", {method: m, file_count: e.target.files.length});
        attempt(m);
      }
    }, true);

    const doc = window.jQuery(document);
    doc.on("shiny:inputchanged", e => {
      const id = e.name, value = e.value;
      if (id === "bt_get_results" && Number(value) > number) {
        flush();
        number = Number(value);
        started = now();
        rendered = false;
        stage = "start_clicked";
        const m = method(), props = {method: m};
        if (receivedFromPicker[m] !== undefined) props.upload_to_start_ms = Math.round(started - receivedFromPicker[m]);
        if (available[m]) {
          props.site_count = available[m].site_count;
          if (!attempts.has(m)) qualify(m, props.site_count,
            available[m].source === "launch" ? "launch" : "accepted_default");
        }
        capture("start_clicked", props, number);
      }
      if (selection[id] && recent(id) && value != null && String(value) !== "") {
        attempt(selection[id]);
        capture("menu_selected", {control: id, method: selection[id]}, number);
      }
      if (menus[id]?.includes(value) && recent(id)) {
        capture("menu_selected", {control: id, choice: value}, number);
      }
      if (id === "an_leaf_map_click" && value && method() === "mapclick") attempt("mapclick");
      if (["quick_view_map_marker_click", "quick_view_map_shape_click"].includes(id) && value && rendered) featureClicks++;
    });
    function recordVisibleTabs() {
      for (const [group, values] of Object.entries(tabs)) {
        const entry = document.querySelector("#" + group + " li.active > a");
        const choice = entry?.dataset.value;
        if (!entry?.getClientRects().length || !values.includes(choice)) {
          delete displayedTabs[group];
        } else if (choice !== displayedTabs[group]) {
          displayedTabs[group] = choice;
          capture("tab_viewed", {control: group, choice, source: recent("tab:" + choice) ? "user" : "app"}, number);
        }
      }
    }
    doc.on("shown.bs.tab", () => {
      recordVisibleTabs();
      refresh();
      requestAnimationFrame(refresh);
    });
    doc.on("shiny:filedownload", e => {
      if (downloads[e.name]) capture("download_requested", {kind: downloads[e.name]}, number);
    });
    doc.on("shiny:error", e => {
      if (!e.error?.message || e.error.type?.includes("shiny.silent.error")) return;
      const known = ["comm_report_html", "quick_view_map", "an_leaf_map", "an_map_text", "interactive_table",
        "summ_display_bar", "summ_display_hist", "report_plot_output", "report_footer_version_date"];
      capture("output_error", {stage, control: known.includes(e.name) ? e.name : "other_output"}, number);
    });
    window.addEventListener("error", e => {
      if (e instanceof ErrorEvent) capture("browser_error", {stage, reason: "javascript_error"}, number);
    });
    window.addEventListener("unhandledrejection", () => capture("browser_error", {stage, reason: "promise_rejection"}, number));
    doc.on("shiny:value", e => {
      if (e.name === "quick_view_map") requestAnimationFrame(attachMap);
    });
    window.Shiny.addCustomMessageHandler("ejam_usage", msg => {
      const {event, run_number: run, ...props} = msg;
      if (!eventNames.has(event)) return;
      if (event === "upload_received") {
        attempts.add(props.method); // includes files dropped onto the upload control
        receivedFromPicker[props.method] = opened[props.method];
        if (opened[props.method] !== undefined) props.upload_to_receipt_ms = Math.round(now() - opened[props.method]);
        delete opened[props.method];
      }
      if (event === "sites_available") {
        const m = props.method;
        available[m] = props;
        if (props.source === "launch") qualify(m, props.site_count, "launch");
        else if (attempts.has(m)) qualify(m, props.site_count, "user");
        if (seenAvailable.has(m)) return;
        seenAvailable.add(m);
      }
      if (event === "analysis_stage" || event === "analysis_finished") stage = props.stage;
      if (event === "analysis_finished" && props.outcome === "success") stage = "results";
      capture(event, props, run);
    });
    doc.on("shiny:sessioninitialized", () => {
      window.Shiny.setInputValue("ejam_usage_visit", visit);
      recordVisibleTabs();
    });
    doc.on("shiny:connected", () => {
      if (connected) capture("reconnected", {stage}, number);
      connected = true;
      disconnected = false;
      refresh();
    });
    doc.on("shiny:disconnected", () => {
      disconnected = true;
      flush(true);
      if (!unloading) capture("disconnected", {stage}, number, true);
    });
    document.addEventListener("visibilitychange", refresh);
    window.addEventListener("pagehide", () => { unloading = true; flush(true); });
    window.addEventListener("pageshow", () => { unloading = false; refresh(); });
    // Bound loss when a tab/process vanishes without a final lifecycle event.
    window.setInterval(() => { if (foregroundSince !== null) { flush(); refresh(); } }, 30000);
    if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", setupReport);
    else setupReport();
    emit("$pageview");
    capture("visit_started", {source: preloaded ? "launch" : "direct"});
  }
  return {beforeSend, start};
})();
