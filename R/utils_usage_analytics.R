############################################################################### #
# Usage analytics for the hosted web app (PostHog)
#
# The PostHog script is added to the page only where a project key is configured
# (see posthog_script() in app_ui.R). On those deploys, app_server() also sends
# EJAM's own events, such as how the sites were selected and how each analysis
# ended. R sends each event to the visitor's browser as a small Shiny message,
# and the browser passes it to PostHog (see usage_events_js()), so the event is
# tied to the same anonymous visitor and session as PostHog's own data.
# With no key configured, these helpers are never called and nothing is sent.
#
# Event names all start with "ejam_". Each one is listed in usage_events_js().
############################################################################### #


#' Is usage analytics turned on for this app?
#'
#' @param key a PostHog project key. The default looks it up the same way
#'   posthog_script() does.
#'
#' @return TRUE if `key` is a PostHog project key (starts with "phc_"), so the
#'   page includes the PostHog script; otherwise FALSE
#'
#' @noRd
#'
usage_analytics_on <- function(key = global_or_param("posthog_key") %||% Sys.getenv("EJAM_POSTHOG_KEY")) {
  length(key) == 1 && !is.na(key) && grepl("^phc_[A-Za-z0-9]+$", key)
}
############################################################################### #


#' Send one usage event from the server to the visitor's browser
#'
#' @param session the Shiny session
#' @param event name of the event, without the "ejam_" prefix
#' @param ... properties of the event, such as method = "NAICS". NULL ones are dropped.
#'
#' @return NULL, invisibly. Analytics never stops the app: a failure to send is ignored.
#'
#' @noRd
#'
usage_event <- function(session, event, ...) {
  properties <- list(...)
  properties <- properties[!vapply(properties, is.null, logical(1))]
  try(session$sendCustomMessage("ejam_usage", list(event = paste0("ejam_", event),
                                                   properties = properties)),
      silent = TRUE)
  invisible(NULL)
}
############################################################################### #


#' How a set of sites was selected in the web app
#'
#' @param method the site-selection method, as current_upload_method() gives it in app_server():
#'   "latlon", "SHP", "FIPS", "FRS" or "EPA_PROGRAM_up" (file upload, or for latlon, SHP and FIPS
#'   also a launch URL or an ejamapp() parameter), "NAICS", "SIC", "MACT", "EPA_PROGRAM_sel" or
#'   "FIPS_PLACE" (picked from a menu), or "mapclick" (points clicked on the map)
#' @param file_uploaded TRUE if a file was uploaded for this method
#' @param from_launch_url TRUE if the sites came in the URL that opened the app
#' @param via_handoff TRUE if that URL used a ?handoff= token (sent by EJScreen, for example)
#' @param picked the codes picked from a menu (NAICS, SIC, MACT, EPA program)
#' @param default_pick the codes that menu shows before anyone changes it
#'
#' @return one of "file_upload", "launch_url", "launch_url_handoff", "ejamapp_param",
#'   "menu", "menu_default" (the menu's starting choice, unchanged), or "map_click"
#'
#' @noRd
#'
usage_selection_source <- function(method, file_uploaded = FALSE, from_launch_url = FALSE,
                                   via_handoff = FALSE, picked = NULL, default_pick = NULL) {
  if (identical(method, "mapclick")) {return("map_click")}
  if (method %in% c("NAICS", "SIC", "MACT", "EPA_PROGRAM_sel", "FIPS_PLACE")) {
    if (length(picked) > 0 && length(default_pick) > 0 &&
        setequal(as.character(picked), as.character(default_pick))) {
      return("menu_default")
    }
    return("menu")
  }
  if (isTRUE(file_uploaded)) {return("file_upload")}
  if (isTRUE(from_launch_url)) {return(if (isTRUE(via_handoff)) "launch_url_handoff" else "launch_url")}
  "ejamapp_param"
}
############################################################################### #


#' Short list of codes, or file types, for a usage event
#'
#' @param x codes picked from a menu, such as NAICS codes, or file names
#' @param file_types if TRUE, `x` is file names and the result lists their extensions
#' @param max most codes to list
#'
#' @return one string such as "313,325" or "dbf,prj,shp,shx", or NULL if `x` is empty
#'
#' @noRd
#'
usage_codes <- function(x, file_types = FALSE, max = 25) {
  x <- as.character(x)
  if (file_types) {x <- tolower(tools::file_ext(x))}
  x <- sort(unique(x[!is.na(x) & nzchar(x)]))
  if (length(x) == 0) {return(NULL)}
  paste(utils::head(x, max), collapse = ",")
}
############################################################################### #


#' JavaScript that passes the server's usage events on to PostHog
#'
#' @details Added to the page by posthog_script(), after PostHog's own script.
#'   It adds two properties to every EJAM event: `visit_id`, a random ID for this
#'   page load (one Shiny session), and `analysis_id` (visit_id plus run_number)
#'   for events about one analysis. It also records `ejam_disconnected` when the
#'   app loses its connection to the server, noting whether an analysis was running,
#'   which is how a crash or timeout during an analysis shows up.
#'
#'   Events the server sends (see app_server.R; all start with "ejam_"):
#'   - file_uploaded: a file arrived for an upload method (method, file_count, file_bytes, file_types)
#'   - sites_selected: a usable set of sites is ready (method, method_category, source,
#'     site_count, invalid_count, codes for menu picks, fips_type for FIPS)
#'   - sites_rejected: the selection was refused, such as a file without usable columns
#'     (method, method_category, source, reason = the message the app showed)
#'   - analysis_started, analysis_finished: one analysis (run_number, method, source,
#'     site_count, radius_miles; then outcome, reason, step, seconds)
#'   - download: a report or table download was requested (kind, format, run_number)
#'
#' @return a string of JavaScript
#'
#' @noRd
#'
usage_events_js <- function() {
  r"---(
(function () {
  var visit = (window.crypto && window.crypto.randomUUID) ? window.crypto.randomUUID() :
    Date.now().toString(16) + Math.random().toString(16).slice(2);
  var run = 0, running = false, leaving = false;
  function send(event, props) {
    props = props || {};
    props.visit_id = visit;
    if (props.run_number) {props.analysis_id = visit + "-" + props.run_number;}
    try {window.posthog.capture(event, props);} catch (e) {}
  }
  function start() {
    if (!window.Shiny || !window.jQuery) {return;}
    window.Shiny.addCustomMessageHandler("ejam_usage", function (msg) {
      var props = msg.properties || {};
      if (msg.event === "ejam_analysis_started") {run = props.run_number; running = true;}
      if (msg.event === "ejam_analysis_finished") {running = false;}
      send(msg.event, props);
    });
    window.addEventListener("beforeunload", function () {leaving = true;});
    window.jQuery(document).on("shiny:disconnected", function () {
      if (leaving) {return;}
      var props = {during_analysis: running};
      if (run) {props.run_number = run;}
      send("ejam_disconnected", props);
    });
  }
  if (document.readyState === "loading") {document.addEventListener("DOMContentLoaded", start);} else {start();}
})();
)---"
}
############################################################################### #
