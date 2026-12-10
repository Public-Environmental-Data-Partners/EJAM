## posthog_script() adds the PostHog analytics tag only where a project key is
## configured, so local runs, tests, and CI send nothing to PostHog.

test_that("posthog_script() adds nothing when no key is configured", {
  withr::local_envvar(EJAM_POSTHOG_KEY = NA)
  expect_null(posthog_script())
  expect_null(posthog_script(""))
  expect_null(posthog_script(NA_character_))
})

test_that("posthog_script() uses the EJAM_POSTHOG_KEY environment variable", {
  withr::local_envvar(EJAM_POSTHOG_KEY = "phc_testKEY123")
  s <- as.character(posthog_script())
  expect_true(startsWith(s, "<script>"))
  expect_true(grepl("posthog.init('phc_testKEY123'", s, fixed = TRUE))
})

test_that("posthog_script() refuses anything but a phc_ project key", {
  expect_warning(x <- posthog_script("phx_personalSecret"), "phc_")
  expect_null(x)
  expect_warning(x <- posthog_script("phc_a'});alert(1);//"), "phc_")
  expect_null(x)
})

test_that("the deployed script protects URL and input data before initializing PostHog", {
  script <- as.character(posthog_script("phc_test"))
  expect_match(script, "before_send: window.EJAMUsage.beforeSend", fixed = TRUE)
  expect_match(script, "autocapture: false", fixed = TRUE)
  expect_match(script, "disable_session_recording: true", fixed = TRUE)
  expect_match(script, "advanced_disable_flags: true", fixed = TRUE)
  expect_match(script, "disable_external_dependency_loading: true", fixed = TRUE)
  expect_match(script, "window.EJAMUsage.start()", fixed = TRUE)
})

test_that("analysis records one terminal outcome with a matching stage and run", {
  messages <- list()
  session <- list(input = list(ejam_usage_visit = paste(rep("a", 32), collapse = "")),
                  sendCustomMessage = function(type, payload) {
                    messages[[length(messages) + 1L]] <<- payload
                  })
  u <- new_usage_session(session, enabled = TRUE)
  u$active <- TRUE
  u$number <- 2L
  u$started <- proc.time()[["elapsed"]]
  u$method <- "FIPS"
  expect_message(usage_stage(u, "analyze_fips"), "EJAM_USAGE")
  expect_message(usage_finish(u, "failed", "no_matching_blockgroups"), "no_matching_blockgroups")
  usage_finish(u, "success")
  expect_length(messages, 2L)
  expect_equal(messages[[2]]$stage, "analyze_fips")
  expect_equal(messages[[2]]$run_number, 2L)
  expect_gte(messages[[2]]$elapsed_ms, 0)
  expect_equal(usage_error_reason(simpleError("cannot allocate vector containing PRIVATE")), "memory_limit")
  u$enabled <- FALSE
  usage_event(u, "unused", diagnostic = TRUE)
  expect_length(messages, 2L)
})

test_that("download generation failures propagate and are counted separately from prepared files", {
  captured <- character()
  session <- list(input = list(), sendCustomMessage = function(type, msg) {
    captured <<- c(captured, msg$outcome)
  })
  u <- new_usage_session(session, enabled = TRUE)
  path <- tempfile()
  on.exit(unlink(path))
  expect_message(usage_download(u, "detailed_excel", "xlsx", path, writeLines("fixture", path)), "prepared")
  expect_error(suppressMessages(usage_download(u, "detailed_excel", "xlsx", path, stop("export failed"))),
               "export failed")
  expect_identical(captured, c("prepared", "failed"))
  u$enabled <- FALSE
  expect_equal(usage_download(u, "detailed_excel", "xlsx", path, 42), 42)
  expect_length(captured, 2L)
})

test_that("browser measurement lifecycle and privacy checks pass", {
  node <- Sys.which("node")
  skip_if(!nzchar(node), "Node required for browser event fixtures")
  withr::local_envvar(EJAM_USAGE_SCRIPT = app_sys("app/analytics/usage.js"))
  expect_equal(system2(node, c("--test", shQuote(test_path("..", "js", "usage.test.cjs")))), 0)
})
