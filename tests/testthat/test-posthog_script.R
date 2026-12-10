## posthog_script() adds the PostHog analytics tag only where a project key is
## configured, so local runs, tests, and CI send nothing to PostHog.

test_that("posthog_script() adds nothing when no key is configured", {
  withr::local_envvar(EJAM_POSTHOG_KEY = NA)
  expect_null(EJAM:::posthog_script())
  expect_null(EJAM:::posthog_script(""))
  expect_null(EJAM:::posthog_script(NA_character_))
})

test_that("posthog_script() uses the EJAM_POSTHOG_KEY environment variable", {
  withr::local_envvar(EJAM_POSTHOG_KEY = "phc_testKEY123")
  s <- as.character(EJAM:::posthog_script())
  expect_true(startsWith(s, "<script>"))
  expect_true(grepl("posthog.init('phc_testKEY123'", s, fixed = TRUE))
})

test_that("posthog_script() refuses anything but a phc_ project key", {
  expect_warning(x <- EJAM:::posthog_script("phx_personalSecret"), "phc_")
  expect_null(x)
  expect_warning(x <- EJAM:::posthog_script("phc_a'});alert(1);//"), "phc_")
  expect_null(x)
})

## usage analytics: the events EJAM sends on a deploy that has a PostHog key
## (helpers in R/utils_usage_analytics.R, called from app_server.R)

test_that("posthog_script() also forwards EJAM's usage events, with PostHog's settings unchanged", {
  s <- as.character(EJAM:::posthog_script("phc_testKEY123"))
  expect_true(grepl("addCustomMessageHandler(\"ejam_usage\"", s, fixed = TRUE))
  expect_true(grepl("ejam_disconnected", s, fixed = TRUE))
  expect_true(grepl("person_profiles: 'identified_only'});", s, fixed = TRUE))
  expect_false(grepl("autocapture:", s, fixed = TRUE)) # PostHog defaults kept, as decided for EJAM and EJScreen
})

test_that("usage_analytics_on() is on only with a phc_ project key", {
  withr::local_envvar(EJAM_POSTHOG_KEY = NA)
  expect_false(EJAM:::usage_analytics_on())
  expect_false(EJAM:::usage_analytics_on(""))
  expect_false(EJAM:::usage_analytics_on(NA_character_))
  expect_false(EJAM:::usage_analytics_on("phx_personalSecret"))
  expect_true(EJAM:::usage_analytics_on("phc_testKEY123"))
  withr::local_envvar(EJAM_POSTHOG_KEY = "phc_testKEY123")
  expect_true(EJAM:::usage_analytics_on())
})

test_that("usage_selection_source() names how sites were selected, for every method", {
  src <- EJAM:::usage_selection_source
  # file uploads, launch URL, ejamapp() parameter
  for (m in c("latlon", "SHP", "FIPS", "FRS", "EPA_PROGRAM_up")) {
    expect_equal(src(m, file_uploaded = TRUE), "file_upload")
  }
  for (m in c("latlon", "SHP", "FIPS")) {
    expect_equal(src(m, from_launch_url = TRUE), "launch_url")
    expect_equal(src(m, from_launch_url = TRUE, via_handoff = TRUE), "launch_url_handoff")
    expect_equal(src(m), "ejamapp_param")
    # an uploaded file replaces sites from the launch URL
    expect_equal(src(m, file_uploaded = TRUE, from_launch_url = TRUE), "file_upload")
  }
  # menus: a changed pick, or the menu's starting choice left as it was
  expect_equal(src("NAICS", picked = c("325", "313"), default_pick = "313"), "menu")
  expect_equal(src("NAICS", picked = "313", default_pick = "313"), "menu_default")
  expect_equal(src("SIC", picked = "2015", default_pick = "2015"), "menu_default")
  expect_equal(src("MACT", picked = "AA", default_pick = "BB"), "menu")
  expect_equal(src("EPA_PROGRAM_sel", picked = "CAMDBS", default_pick = "CAMDBS"), "menu_default")
  expect_equal(src("FIPS_PLACE", picked = NULL), "menu")
  # clicks on the map
  expect_equal(src("mapclick"), "map_click")
})

test_that("usage_codes() lists codes or file types briefly", {
  expect_equal(EJAM:::usage_codes(c("325", "313", "313", NA, "")), "313,325")
  expect_null(EJAM:::usage_codes(NULL))
  expect_equal(EJAM:::usage_codes(c("a.SHP", "a.dbf", "a.shx", "a.prj"), file_types = TRUE), "dbf,prj,shp,shx")
  expect_equal(EJAM:::usage_codes(as.character(1:100), max = 3), "1,10,100")
})

test_that("usage_event() sends one ejam_ event to the browser, dropping NULL properties, and never errors", {
  sent <- list()
  session <- list(sendCustomMessage = function(type, message) {sent[[length(sent) + 1]] <<- list(type = type, message = message)})
  EJAM:::usage_event(session, "sites_selected", method = "NAICS", source = "menu", codes = NULL, site_count = 12)
  expect_length(sent, 1)
  expect_equal(sent[[1]]$type, "ejam_usage")
  expect_equal(sent[[1]]$message$event, "ejam_sites_selected")
  expect_equal(sent[[1]]$message$properties, list(method = "NAICS", source = "menu", site_count = 12))
  broken <- list(sendCustomMessage = function(type, message) stop("socket closed"))
  expect_silent(EJAM:::usage_event(broken, "download", kind = "results_table"))
})
