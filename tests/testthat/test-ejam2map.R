############################################## #

test_that("map2browser() works latlon", {
  testthat::skip_if_not(interactive(), message = "skipping because browse only works when interactive()")
  expect_no_error({
    suppressWarnings(
      x <-  map2browser(ejam2map(testoutput_ejamit_10pts_1miles))
    )
    # file.exists(x) # tricky to test for that
  })
  expect_true(is.character(x))
  expect_true(length(x) == 1)
})
############################################## #


test_that("ejam2map() works latlon", {
  expect_no_error({
    suppressWarnings({
      mymap = ejam2map(testoutput_ejamit_10pts_1miles, launch_browser = FALSE)
    })
  })
  expect_true("leaflet" %in% class(mymap))

  expect_no_error(
    popups <- map2popups(mymap)
  )
  # # htmltools::html_print( shiny::HTML(popups))
  expect_equal(length(popups),
               NROW(testoutput_ejamit_10pts_1miles$results_bysite))

  ## are URLs of reports  missing ?
  expect_no_error(
    urls <- map2popups_urls(mymap)
  )
  expect_equal(length(urls),
               NROW(testoutput_ejamit_10pts_1miles$results_bysite)
  )



})
############################################## #

test_that("map popups honor sitenumber_label for a regenerated 1-site run (issue #348)", {
  # (Public-Environmental-Data-Partners/EJAM#348) The API's per-site report links re-analyze
  # one site that was row N of a larger analysis, so the regenerated results_bysite has the
  # auto row-number ejam_uniq_id of 1. The report header shows "(Site N)" via ejam2report()'s
  # display-only sitenumber_label; the map marker popup must match, not say "Site 1".
  out1 <- testoutput_ejamit_10pts_1miles$results_bysite[1, ] # ejam_uniq_id is 1, as in a regenerated run

  # popup builder itself
  pop <- popup_from_ejscreen(out1, sitenumber_label = 5)
  expect_true(grepl("(Site 5)", pop, fixed = TRUE))
  expect_true(grepl("Site ID: 5", pop, fixed = TRUE))
  expect_false(grepl("ejam_uniq_id 1", pop, fixed = TRUE)) # auto row id would contradict the label
  expect_false(grepl("(Site 1", pop, fixed = TRUE))

  # via mapfastej(), as ejam2report() builds the 1-site latlon map
  suppressWarnings({
    mymap <- mapfastej(out1, radius = 1, sitenumber_label = 5)
  })
  pp <- map2popups(mymap)
  expect_true(any(grepl("(Site 5)", pp, fixed = TRUE)))
  expect_false(any(grepl("ejam_uniq_id 1", pp, fixed = TRUE)))

  # without a label, popups are unchanged
  suppressWarnings({
    mymap0 <- mapfastej(out1, radius = 1)
  })
  pp0 <- map2popups(mymap0)
  expect_true(any(grepl("(Site 1, ejam_uniq_id 1)", pp0, fixed = TRUE)))

  # label is display-only for a single site: ignored for a multisite table
  popmulti <- popup_from_ejscreen(testoutput_ejamit_10pts_1miles$results_bysite, sitenumber_label = 5)
  expect_true(grepl("(Site 2, ejam_uniq_id 2)", popmulti[2], fixed = TRUE))

  # a numeric ejam_uniq_id that is NOT the auto row-number of a regenerated run
  # (does not equal 1, the row index of a 1-row table) is kept alongside the label
  out5 <- testoutput_ejamit_10pts_1miles$results_bysite[5, ] # ejam_uniq_id is 5
  popkeep <- popup_from_ejscreen(out5, sitenumber_label = 7)
  expect_true(grepl("(Site 7, ejam_uniq_id 5)", popkeep, fixed = TRUE))
  expect_true(grepl("Site ID (ejam_uniq_id): 5", popkeep, fixed = TRUE))

  # an invalid label (not a number or short text) is ignored, leaving popups unchanged
  popbad <- popup_from_ejscreen(out1, sitenumber_label = TRUE)
  expect_true(grepl("(Site 1, ejam_uniq_id 1)", popbad, fixed = TRUE))
})
############################################## #

# need more tests

## how to check polygons shown are good?

# etc.

############################################## #

############################################## ############################################### #
test_that("ejam2map() works fips given shp", {
  expect_no_error({
    suppressWarnings({
      mymap = ejam2map(testoutput_ejamit_fips_counties,
                   shp = shapes_from_fips(  testinput_fips_counties),
                   launch_browser = FALSE
      )
    })
  })
  expect_true("leaflet" %in% class(mymap))

  expect_no_error(
    popups <- map2popups(mymap)
  )
  # # htmltools::html_print( shiny::HTML(popups))
  expect_equal(length(popups),
               NROW(testoutput_ejamit_fips_counties$results_bysite))

  expect_no_error(
    urls <- map2popups_urls(mymap)
  )
  expect_equal(length(urls),
               NROW(testoutput_ejamit_fips_counties$results_bysite)
  )


})
############################################## #
test_that("ejam2map() works fips not given shp", {
  expect_no_error({
    suppressWarnings({
      mymap = ejam2map(testoutput_ejamit_fips_counties, launch_browser = FALSE)


    })
  })
  expect_true("leaflet" %in% class(mymap))

  expect_no_error(
    popups <- map2popups(mymap)
  )
  # # htmltools::html_print( shiny::HTML(popups))
  expect_equal(length(popups),
               NROW(testoutput_ejamit_fips_counties$results_bysite))

  expect_no_error(
    urls <- map2popups_urls(mymap)
  )
  expect_equal(length(urls),
               NROW(testoutput_ejamit_fips_counties$results_bysite)
  )

})
############################################## #

test_that("ejam2map() works latlon sitenumber=2", {
  expect_no_error({
    suppressWarnings({
      x = ejam2map(testoutput_ejamit_10pts_1miles,
                   sitenumber = 2,
                   launch_browser = F
      )
    })
  })
  expect_true("leaflet" %in% class(x))

})
################################################################################ ############# #
test_that("ejam2map() works fips given shp, sitenumber=2", {
  expect_no_error({
    suppressWarnings({
      x = ejam2map(testoutput_ejamit_fips_counties,
                   shp = shapes_from_fips(testinput_fips_counties),
                   sitenumber = 2,
                   launch_browser = F
      )
    })
  })
  expect_true("leaflet" %in% class(x))

  expect_no_error(
    popups <- map2popups(x)
  )
  expect_equal(length(popups), 1)

})
################################################################################ ############# #

test_that("ejam2map() sitenumber is a row number even if earlier sites are invalid (issue #801)", {
  mapped <- NULL
  testthat::local_mocked_bindings(
    mapfast = function(mydf, ...) {
      mapped <<- mydf$ejam_uniq_id
      leaflet::leaflet()
    },
    map_ejam_plus_shp = function(shp, out, ...) {
      mapped <<- out$results_bysite$ejam_uniq_id
      leaflet::leaflet()
    },
    .package = "EJAM"
  )
  # 5 points, the first 2 invalid
  out <- list(sitetype = "latlon", results_bysite = data.frame(
    ejam_uniq_id = 1:5, pop = c(0, 0, 100, 200, 300),
    valid = c(FALSE, FALSE, TRUE, TRUE, TRUE),
    invalid_msg = c("latlon missing", "latlon missing", "", "", ""),
    lat = c(NA, NA, 38, 39, 40), lon = c(NA, NA, -75, -76, -77), radius.miles = 1
  ))
  for (as_dt in c(FALSE, TRUE)) {
    if (as_dt) out$results_bysite <- data.table::as.data.table(out$results_bysite)
    for (n in 3:5) {
      # sitenumber 4 and 5 are more than the 3 valid sites, and used to map all 5 sites
      expect_no_warning(ejam2map(out, sitenumber = n, launch_browser = FALSE))
      expect_identical(mapped, n)
    }
    # an invalid site can be chosen, with a warning that says why it may not be on the map
    expect_warning(
      ejam2map(out, sitenumber = 2, launch_browser = FALSE),
      "Site 2 is not a valid site \\(latlon missing\\)"
    )
    expect_identical(mapped, 2L)
    # out of range, zero, or omitted still means all sites
    for (n in list(6, 0, NULL)) {
      ejam2map(out, sitenumber = n, launch_browser = FALSE)
      expect_identical(mapped, 1:5)
    }
  }
  # a table that has no valid column: every row is taken to be a valid site
  out$results_bysite <- as.data.frame(out$results_bysite)[3:5, c("ejam_uniq_id", "pop", "lat", "lon", "radius.miles")]
  ejam2map(out, sitenumber = 2, launch_browser = FALSE)
  expect_identical(mapped, 4L)

  # FIPS, with an invalid code listed second: sitenumber 4 used to map all 3 counties
  out <- list(sitetype = "fips", results_bysite = data.frame(
    ejam_uniq_id = c("10001", NA, "10003", "10005"), pop = c(100, 0, 200, 300),
    valid = c(TRUE, FALSE, TRUE, TRUE), invalid_msg = c("", "invalid FIPS", "", ""),
    radius.miles = 0
  ))
  shp <- sf::st_as_sf(data.frame(id = 1:4, lon = -75, lat = 39), coords = c("lon", "lat"), crs = 4326)
  ejam2map(out, shp = shp, sitenumber = 4, launch_browser = FALSE)
  expect_identical(mapped, "10005")
  ejam2map(out, shp = shp, sitenumber = 3, launch_browser = FALSE)
  expect_identical(mapped, "10003")
})
############################################## #

test_that("ejam2map() works given shp", {
  expect_no_error({
    suppressWarnings({
      x = ejam2map(testoutput_ejamit_shapes_2,
                   shp = testinput_shapes_2,
                   # sitenumber = 0,
                   launch_browser = F
      )
    })
  })
  expect_true("leaflet" %in% class(x))
})
############################################## #
test_that("ejam2map()  missing shp", {
  expect_error({
    suppressWarnings({
      x = ejam2map(testoutput_ejamit_shapes_2,
                   # shp = testinput_shapes_2,
                   # sitenumber = 0,
                   launch_browser = F
      )
    })
  })
  # expect_true("leaflet" %in% class(x))
})
############################################## #
test_that("ejam2map() works given shp, sitenumber=2", {
  expect_no_error({
    suppressWarnings({
      x = ejam2map(testoutput_ejamit_shapes_2,
                   shp = testinput_shapes_2,
                   sitenumber = 2,
                   launch_browser = F
      )
    })
  })
  expect_true("leaflet" %in% class(x))

  # expect_equal(  ,
  # 2    # ***
  # )


})
############################################## ############################################### #

test_that("ejam2map forwards helper colors for point and polygon maps", {
  forwarded <- NULL
  testthat::local_mocked_bindings(
    mapfast = function(mydf, radius, column_names, launch_browser, color, sitenumber_label, popup_style) {
      forwarded <<- list(color = color, label = sitenumber_label)
      leaflet::leaflet()
    },
    map_ejam_plus_shp = function(shp, out, radius_buffer, launch_browser,
                                color, sitenumber_label, popup_style) {
      forwarded <<- list(color = color, label = sitenumber_label)
      leaflet::leaflet()
    },
    .package = "EJAM"
  )
  colors <- EJAM:::pctile2color(c(80, 95))
  out <- list(sitetype = "latlon", results_bysite = data.frame(
    ejam_uniq_id = 1:2, pop = c(100, 200), lat = c(38, 39), lon = c(-75, -76),
    radius.miles = 0
  ))
  m <- ejam2map(out, radius = 0, launch_browser = FALSE, color = colors,
                sitenumber_label = 7)
  expect_s3_class(m, "leaflet")
  expect_identical(forwarded, list(color = c("yellow", "red"), label = 7))

  out$sitetype <- "shp"
  shp <- sf::st_as_sf(out$results_bysite, coords = c("lon", "lat"), crs = 4326)
  m <- ejam2map(out, shp = shp, radius = 0, launch_browser = FALSE,
                color = colors, sitenumber_label = 7)
  expect_s3_class(m, "leaflet")
  expect_identical(forwarded, list(color = c("yellow", "red"), label = 7))
})

############################################## #

test_that("ejam2map maps indicator columns to colors for points and polygons", {
  forwarded <- NULL
  testthat::local_mocked_bindings(
    mapfast = function(mydf, radius, column_names, launch_browser, color, sitenumber_label, popup_style) {
      forwarded <<- color
      leaflet::leaflet()
    },
    map_ejam_plus_shp = function(shp, out, radius_buffer, launch_browser, color, sitenumber_label, popup_style) {
      forwarded <<- color
      leaflet::leaflet()
    },
    .package = "EJAM"
  )
  out <- list(sitetype = "latlon", results_bysite = data.frame(
    ejam_uniq_id = 1:2, pop = c(100, 200), valid = TRUE,
    lat = c(38, 39), lon = c(-75, -76), radius.miles = 0,
    pctile.proximity.npl = c(79, 95),
    ratio.to.state.avg.pctlowinc = c(1.06, 3)
  ))
  for (as_dt in c(FALSE, TRUE)) {
    if (as_dt) out$results_bysite <- data.table::as.data.table(out$results_bysite)
    for (site_type in c("latlon", "fips")) {
      out$sitetype <- site_type
      shp <- if (site_type == "fips") {
        sf::st_as_sf(as.data.frame(out$results_bysite), coords = c("lon", "lat"), crs = 4326)
      } else NULL
      ejam2map(out, shp = shp, launch_browser = FALSE, color = "pctile.proximity.npl")
      expect_identical(forwarded, c("gray", "red"))
      ejam2map(out, shp = shp, launch_browser = FALSE, color = "ratio.to.state.avg.pctlowinc")
      expect_identical(forwarded, c("yellow", "red"))
      ejam2map(out, shp = shp, sitenumber = 2, launch_browser = FALSE, color = "pctile.proximity.npl")
      expect_identical(forwarded, "red")
      ejam2map(out, shp = shp, launch_browser = FALSE, color = "pop")
      expect_length(forwarded, 2)
      expect_true(all(grepl("^#[0-9A-Fa-f]{6}$", forwarded)))
      expect_length(unique(forwarded), 2)
    }
  }
})

############################################## #

test_that("ejam2map rejects unknown color columns before drawing or downloading", {
  forwarded <- NULL
  testthat::local_mocked_bindings(
    mapfast = function(mydf, radius, column_names, launch_browser, color, sitenumber_label, popup_style) {
      forwarded <<- color
      leaflet::leaflet()
    },
    shapes_from_fips = function(...) stop("Unexpected geometry download"),
    .package = "EJAM"
  )
  out <- list(sitetype = "fips", results_bysite = data.frame(
    ejam_uniq_id = "01003", pop = 100, valid = TRUE, radius.miles = 0
  ))
  expect_error(
    ejam2map(out, color = "percentile.pctlowinc", launch_browser = FALSE),
    "color = 'percentile[.]pctlowinc' is not a column.*valid R color"
  )
  expect_null(forwarded)
  out$sitetype <- "latlon"
  for (color in c("red", "#0070C0", "transparent")) {
    ejam2map(out, color = color, launch_browser = FALSE)
    expect_identical(forwarded, color)
  }
})
