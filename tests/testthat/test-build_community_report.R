
## Tests for build_community_report() and build_barplot_report()
## focusing on the filename parameter: when provided, the HTML must be
## written to that file AND still be returned (identical to the filename=NULL
## return), since callers and the report .Rmd templates use the return value.
## (Previously the filename branch discarded the content, which is the root
## cause behind the empty saved reports addressed in
## Public-Environmental-Data-Partners/EJAM#471.)

test_that("build_community_report(filename=NULL) returns the report HTML", {
  returned <- EJAM:::build_community_report(
    output_df = testoutput_ejamit_10pts_1miles$results_overall,
    analysis_title = "MARKER TITLE nullcase",
    report_title = "Test Report",
    in_shiny = FALSE
  )
  expect_s3_class(returned, "html")
  expect_match(as.character(returned), "MARKER TITLE nullcase", fixed = TRUE)
})

test_that("build_community_report(filename=) writes the HTML to the file and still returns it", {
  outfile <- file.path(tempdir(), "build_community_report_test_output.html")
  on.exit(unlink(outfile), add = TRUE)

  returned <- EJAM:::build_community_report(
    output_df = testoutput_ejamit_10pts_1miles$results_overall,
    analysis_title = "MARKER TITLE filecase",
    report_title = "Test Report",
    in_shiny = FALSE,
    filename = outfile
  )

  # return value must be the same HTML as in the filename=NULL case, not NULL
  expect_s3_class(returned, "html")
  expect_match(as.character(returned), "MARKER TITLE filecase", fixed = TRUE)

  # and the same content must have been saved to the file
  expect_true(file.exists(outfile))
  saved <- paste(readLines(outfile, warn = FALSE), collapse = "\n")
  expect_match(saved, "MARKER TITLE filecase", fixed = TRUE)
  expect_identical(trimws(saved), trimws(as.character(returned)))
})

test_that("build_community_report() derives totalpop from output_df$pop when not provided", {
  out <- testoutput_ejamit_10pts_1miles$results_overall
  expected_popstr <- prettyNum(round(as.numeric(out$pop), 0), big.mark = ",")
  returned <- EJAM:::build_community_report(
    output_df = out,
    analysis_title = "irrelevant",
    report_title = "Test Report"
  )
  expect_match(as.character(returned), expected_popstr, fixed = TRUE)
})

test_that("Community Report shows state ratios before US ratios in both tables", {
  out <- as.data.frame(testoutput_ejamit_10pts_1miles$results_overall)
  out$ratio.to.state.avg.pm <- 3.2
  out$ratio.to.avg.pm <- 1.5
  out$pctunder5 <- 0.05
  out$ratio.to.state.avg.pctunder5 <- 1.6
  out$ratio.to.avg.pctunder5 <- 2.4
  flagged <- data.frame(
    Indicator = "Residents with a school in their blockgroup",
    Percent_of_these_People = 25,
    ratio_to_state_avg = 2.1,
    ratio = 0.8
  )

  html <- build_community_report(
    output_df = out,
    show_ratios_in_report = TRUE,
    extratable_show_ratios_in_report = TRUE,
    extratable_list_of_sections = list(Age = "pctunder5"),
    flagged_areas_df = flagged
  )
  tables <- xml2::xml_find_all(xml2::read_html(as.character(html)),
                               "//table[@id='data-indicators-table']")
  expect_length(tables, 2L)
  for (tbl in tables) {
    headers <- tail(xml2::xml_find_all(tbl, "./thead/tr/th"), 2)
    expect_identical(xml2::xml_text(headers, trim = TRUE),
                     c("RATIO TO STATE AVG", "RATIO TO US AVG"))
  }
  pm_ratios <- tail(xml2::xml_find_all(tables[[1]],
    "./tbody/tr[td[@headers='data-indicators-table-pm']]/td"), 2)
  expect_equal(as.numeric(xml2::xml_text(pm_ratios)), c(3.2, 1.5))
  extra_ratios <- xml2::xml_find_all(tables[[2]], "./tbody/tr[td]/td[position() > 2]")
  expect_equal(as.numeric(xml2::xml_text(extra_ratios)), c(1.6, 2.4, 2.1, 0.8))
})

test_that("build_community_report(filename=) errors clearly when the folder does not exist", {
  badpath <- file.path(tempdir(), "no_such_subfolder_for_test", "report.html")
  expect_error(
    EJAM:::build_community_report(
      output_df = testoutput_ejamit_10pts_1miles$results_overall,
      analysis_title = "irrelevant",
      report_title = "Test Report",
      filename = badpath
    ),
    "does not exist"
  )
})

test_that("build_barplot_report(filename=) writes the HTML to the file and still returns it", {
  outfile <- file.path(tempdir(), "build_barplot_report_test_output.html")
  on.exit(unlink(outfile), add = TRUE)

  returned <- EJAM:::build_barplot_report(
    analysis_title = "MARKER BARPLOT TITLE",
    totalpop = "1,234",
    locationstr = "Test location",
    report_title = "Test Barplot Report",
    in_shiny = FALSE,
    filename = outfile
  )

  expect_s3_class(returned, "html")
  expect_match(as.character(returned), "MARKER BARPLOT TITLE", fixed = TRUE)

  expect_true(file.exists(outfile))
  saved <- paste(readLines(outfile, warn = FALSE), collapse = "\n")
  expect_match(saved, "MARKER BARPLOT TITLE", fixed = TRUE)
  expect_identical(trimws(saved), trimws(as.character(returned)))
})

test_that("report CSS and app <head> reference no assets the app does not serve (#588)", {
  # The community report CSS was copied from EPA's Esri/ArcGIS stylesheet, which
  # points at Esri theme images and fonts (../themes/base/..., dgrid icons) that
  # EJAM never ships, so each one was a 404 in the web app.
  for (f in c("main.css", "main_withbreaks.css")) {
    css <- paste(readLines(app_sys("report", "community_report", f), warn = FALSE), collapse = "\n")
    expect_false(grepl("../themes/base/", css, fixed = TRUE), info = f)
    expect_false(grepl("../../dgrid/css/images/", css, fixed = TRUE), info = f)
  }
  # The app <head> must not link favicon/manifest files at the site root, where
  # the app does not serve them (golem serves inst/app/www under www/).
  head_html <- paste(as.character(golem_add_external_resources()), collapse = "\n")
  for (x in c("site.webmanifest", "safari-pinned-tab.svg", "browserconfig.xml", "href=\"favicon-32x32.png\"", "href=\"apple-touch-icon.png\"")) {
    expect_false(grepl(x, head_html, fixed = TRUE), info = x)
  }
  # The in-app report must not link communityreport.css (the app includes it
  # already and does not serve it at the root); a standalone report still must.
  expect_false(grepl("communityreport.css", generate_html_header(in_shiny = TRUE), fixed = TRUE))
  expect_true(grepl("communityreport.css", generate_html_header(in_shiny = FALSE), fixed = TRUE))
})
