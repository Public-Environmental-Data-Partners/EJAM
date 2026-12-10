# Per-Shiny-session state. No calls to PostHog from the R process.
usage_key <- function() {
  global_or_param("posthog_key") %||% Sys.getenv("EJAM_POSTHOG_KEY")
}

usage_enabled <- function(key) {
  is.character(key) && length(key) == 1L && !is.na(key) && grepl("^phc_[A-Za-z0-9]+$", key)
}

new_usage_session <- function(session, enabled = usage_enabled(usage_key())) {
  u <- new.env(parent = emptyenv())
  u$enabled <- enabled
  u$session <- session
  u$number <- 0L
  u$stage <- "site_selection"
  u$active <- FALSE
  u
}

usage_event <- function(u, event, ..., diagnostic = FALSE) {
  if (!u$enabled) return(invisible(NULL))
  # The only strings passed by callers are app-defined enums. Errors in logging
  # (e.g. a closed socket) must never affect the analysis or its error handling.
  fields <- list(...)
  if (diagnostic) {
    tryCatch({
      visit <- shiny::isolate(u$session$input$ejam_usage_visit)
      if (!is.character(visit) || length(visit) != 1L || !grepl("^[0-9a-f]{32}$", visit)) visit <- "unknown"
      message("EJAM_USAGE ", jsonlite::toJSON(c(list(event = event, visit_id = visit), fields),
                                              auto_unbox = TRUE, null = "null"))
    }, error = function(e) invisible(NULL))
  }
  tryCatch(u$session$sendCustomMessage("ejam_usage", c(list(event = event), fields)),
           error = function(e) invisible(NULL))
}

usage_stage <- function(u, stage) {
  if (!u$enabled) return(invisible(NULL))
  u$stage <- stage
  usage_event(u, "analysis_stage", run_number = u$number, method = u$method,
              stage = stage, diagnostic = TRUE)
}

usage_finish <- function(u, outcome, reason = "none", site_count = NULL) {
  if (!u$active) return(invisible(NULL))
  u$active <- FALSE
  usage_event(u, "analysis_finished", run_number = u$number, method = u$method, stage = u$stage,
              outcome = outcome, reason = reason, site_count = site_count,
              elapsed_ms = round(1000 * (proc.time()[["elapsed"]] - u$started)), diagnostic = TRUE)
}

usage_download <- function(u, kind, format, file, generate) {
  if (!u$enabled) return(force(generate))
  run_number <- u$number
  force(format)
  prepared <- FALSE
  on.exit(usage_event(u, "download_outcome", run_number = run_number, kind = kind, format = format,
                      outcome = if (prepared) "prepared" else "failed", diagnostic = TRUE))
  result <- force(generate)
  prepared <- isTRUE(file.size(file) > 0)
  invisible(result)
}

usage_error_reason <- function(e) {
  if (inherits(e, "shiny.silent.error")) return("validation")
  if (grepl("vector memory limit|cannot allocate vector|memory exhausted", conditionMessage(e),
            ignore.case = TRUE)) return("memory_limit")
  "r_error"
}
