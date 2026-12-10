// Run with node --test tests/js/usage.test.cjs. No browser tracking or network.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");
const {webcrypto} = require("node:crypto");

function visitFixture() {
  const listeners = {}, events = [], gesture = {}, clock = {time: 0};
  let incoming, observeReport, checkpoint, visible = false, marker = null;
  const report = {querySelector: () => marker, getClientRects: () => visible ? [1] : []};
  const doc = {
    readyState: "complete", hidden: false,
    addEventListener: (type, fn) => { listeners[type] = fn; },
    getElementById: id => id === "comm_report_html" ? report : {value: "FIPS"},
    querySelector: selector => selector.includes("ss_choose_method") ? {value: "upload"} :
      {dataset: {value: visible ? "See Results" : "Site Selection"}, getClientRects: () => [1]}
  };
  const location = {origin: "https://example.org", search: "?unused=PRIVATE"};
  const window = {
    crypto: webcrypto, location, document: doc, URLSearchParams, performance: {now: () => clock.time},
    requestAnimationFrame: fn => fn(), MutationObserver: class {constructor(fn) {observeReport = fn;} observe() {}},
    Shiny: {addCustomMessageHandler: (_, fn) => { incoming = fn; }, setInputValue() {}},
    jQuery: () => ({on: (type, fn) => { listeners[type] = fn; }}),
    addEventListener: (type, fn) => { listeners[type] = fn; },
    setInterval: fn => { checkpoint = fn; },
    HTMLWidgets: {find: () => ({getMap: () => ({on: (type, fn) => { gesture[type] = fn; }})})},
    posthog: {capture: (event, properties) => events.push({event, ...properties})}
  };
  window.window = window;
  vm.runInNewContext(fs.readFileSync(process.env.EJAM_USAGE_SCRIPT || path.join(__dirname, "../../inst/app/analytics/usage.js"), "utf8"), window);
  window.EJAMUsage.start();
  const send = (event, props) => incoming({event, ...props});
  const input = (name, value) => listeners["shiny:inputchanged"]({name, value});
  const display = run => {
    marker = {dataset: {ejamReportRun: String(run)}};
    visible = true;
    observeReport();
  };
  return {window, clock, doc, listeners, gesture, events, send, input, display, checkpoint,
    of: name => events.filter(e => e.event === "ejam_" + name)};
}

test("upload, default selection, repeat runs and foreground intervals stay distinct", () => {
  const f = visitFixture();
  f.send("sites_available", {method: "FIPS", site_count: 1, source: "app"});
  assert.equal(f.of("sites_specified").length, 0);
  f.input("bt_get_results", 0);
  f.clock.time = 10;
  f.listeners.click({target: {closest: selector => selector === "input[type=file]" ? {id: "ss_upload_fips"} : null}});
  f.clock.time = 15;
  f.send("upload_received", {method: "FIPS", bytes: 2000, file_count: 1});
  f.send("sites_available", {method: "FIPS", site_count: 5, source: "app"});
  f.send("sites_available", {method: "FIPS", site_count: 5, source: "app"});
  assert.equal(f.of("sites_specified").length, 1);
  assert.equal(f.of("sites_specified")[0].source, "user");
  assert.equal(f.of("upload_received")[0].upload_to_receipt_ms, 5);
  f.clock.time = 30;
  f.input("bt_get_results", 1);
  f.clock.time = 80;
  f.display(1);
  f.clock.time = 100;
  f.doc.hidden = true;
  f.listeners.visibilitychange();
  f.clock.time = 200;
  f.doc.hidden = false;
  f.listeners.visibilitychange();
  f.clock.time = 220;
  f.checkpoint();
  f.clock.time = 230;
  f.input("bt_get_results", 2);
  f.display(1); // previously rendered report
  assert.equal(f.of("results_visible").length, 1);
  f.clock.time = 260;
  f.display(2);
  assert.deepEqual(f.of("results_visible").map(e => e.start_to_visible_ms), [50, 30]);
  assert.deepEqual(f.of("results_viewed").map(e => e.foreground_ms), [20, 20, 10]);
  assert.equal(f.of("start_clicked")[0].upload_to_start_ms, 20);
  assert.equal(f.of("start_clicked")[0].site_count, 5);
  assert.notEqual(f.of("start_clicked")[0].analysis_id, f.of("start_clicked")[1].analysis_id);
});

test("map counts, downloads, error and disconnect events retain safe context", () => {
  const f = visitFixture();
  f.input("bt_get_results", 1);
  f.display(1);
  f.listeners["shiny:value"]({name: "quick_view_map"});
  const mapTarget = {closest: selector => selector === "#quick_view_map" ? {} : null};
  f.listeners.pointerdown({type: "pointerdown", target: mapTarget, isTrusted: true});
  f.gesture.zoomend(); // app fitBounds after an unrelated pointer gesture
  f.listeners.wheel({type: "wheel", target: mapTarget, isTrusted: true});
  f.gesture.zoomend();
  f.gesture.dragend();
  f.input("quick_view_map_shape_click", {lat: 11, lng: 22, id: "PRIVATE"});
  f.listeners["shiny:filedownload"]({name: "download_results_spreadsheet", href: "PRIVATE"});
  f.listeners["shiny:error"]({name: "PRIVATE", error: {message: "PRIVATE"}});
  f.listeners["shiny:disconnected"]();
  assert.deepEqual(f.of("map_used").map(e => [e.zooms, e.pans, e.feature_clicks]), [[1, 1, 1]]);
  assert.equal(f.of("download_requested")[0].kind, "detailed_excel");
  assert.equal(f.of("output_error")[0].control, "other_output");
  assert.equal(f.of("disconnected").length, 1);
  assert.equal(JSON.stringify(f.events).includes("PRIVATE"), false);
});

test("default, launch and manual selections have distinct origins", () => {
  for (const source of ["app", "launch"]) {
    const f = visitFixture();
    f.send("sites_available", {method: "FIPS", site_count: 1, source});
    f.input("bt_get_results", 1);
    assert.deepEqual(f.of("sites_specified").map(e => e.source),
      [source === "launch" ? "launch" : "accepted_default"]);
  }
});

test("changing the selection menu does not turn a default into a manual selection", () => {
  const f = visitFixture();
  const control = {querySelector: () => ({id: "ss_choose_method_drop"})};
  const target = {closest: selector => selector === ".shiny-input-container" ? control : null};
  f.listeners.pointerdown({type: "pointerdown", target, isTrusted: true});
  f.input("ss_choose_method_drop", "NAICS");
  f.send("sites_available", {method: "NAICS", site_count: 4, source: "app"});
  assert.equal(f.of("menu_selected").length, 1);
  assert.equal(f.of("selection_attempted").length, 0);
  assert.equal(f.of("sites_specified").length, 0);
});

test("SDK enrichment, referrers, nested person properties and unexpected event types are dropped", () => {
  const {window} = visitFixture();
  const filter = window.EJAMUsage.beforeSend;
  const event = filter({event: "ejam_start_clicked", $set: {value: "PRIVATE"}, properties: {
    analysis_id: "safe", $current_url: "https://example.org/?key=PRIVATE", $referrer: "PRIVATE",
    $set_once: {location: "PRIVATE"}, filename: "PRIVATE", choice: ["PRIVATE"]
  }});
  assert.equal(event.properties.analysis_id, "safe");
  assert.equal(event.properties.$current_url, "https://example.org/");
  assert.equal(JSON.stringify(event).includes("PRIVATE"), false);
  assert.equal(filter({event: "$autocapture", properties: {}}), null);
});
