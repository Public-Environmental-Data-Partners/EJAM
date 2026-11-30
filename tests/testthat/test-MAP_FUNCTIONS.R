# popup_from_ejscreen()
# popup_from_any()
# popup_from_df() - will deprecate once confirm popup_from_any() works in its place
# popup_from_uploadedpoints()

# mapfast()
# mapfastej()

# ejam2map()
# map2browser()


# map_facilities_proxy()
# mapfastej_counties()
# map_blockgroups_over_blocks()
# map_shapes_plot()
# map_shapes_leaflet_proxy()
# map_shapes_mapview  # If mapview pkg available
# shapes_counties_from_countyfips() #Get Counties boundaries via API, to map them
# shapes_blockgroups_from_bgfips()
# mapfast_gg()
############################################## #

test_that("popup_from_ejscreen() works even if 1 row or 1 indicator", {
  expect_no_error({
    suppressWarnings({
      x = popup_from_ejscreen(testoutput_ejamit_10pts_1miles$results_bysite[1:2,])

      # only one place (one row)
      x = popup_from_ejscreen(testoutput_ejamit_10pts_1miles$results_bysite[1,])
    })
  })
  expect_no_error({
    suppressWarnings({
      # what if only some indicators available??
      x10 = popup_from_ejscreen(testoutput_ejamit_10pts_1miles$results_bysite[,  1:20])
      # what if try to use for other table than supposed to
      x = popup_from_ejscreen(testpoints_10[1:2,])
    })
  })
  expect_equal(10, length(grep('long', x10)))
})
############################################## #

test_that("popup_from_ejscreen() handles zero-row results after invalid shapes are dropped", {
  zero_rows <- testoutput_ejamit_10pts_1miles$results_bysite[0, ]
  popups <- NULL

  expect_no_error({
    suppressWarnings({
      popups <- popup_from_ejscreen(zero_rows)
    })
  })
  expect_identical(popups, character(0))
})
############################################## #

test_that("popup_from_any() works even if 1 row or 1 indicator", {
  expect_no_error({
    suppressMessages({

      x1 = popup_from_any(testpoints_10[1:2,])

      x2 = popup_from_any(testoutput_ejamit_10pts_1miles$results_bysite[1:2,], column_names = names_d, labels = fixcolnames(names_d, "r", "short"))
      x3 = popup_from_any(testoutput_ejamit_10pts_1miles$results_bysite[1:2,],  n = 7) # only uses the first 7 columns so NA reported for all others which seems not ideal
      length(x3)

      # only one place (one row)
      x4 = popup_from_any(testpoints_10[1,])

      # only one indicator
      x5 = popup_from_any(testoutput_ejamit_10pts_1miles$results_bysite[1:2,],  column_names = "pop")
      x5b = popup_from_any(testoutput_ejamit_10pts_1miles$results_bysite[1,],  n = 1) #  # one row, one indicator
      x5c = popup_from_any(testoutput_ejamit_10pts_1miles$results_bysite[1,],  column_names = "pctlowinc") #  # one row, one indicator

      # if data.table format
      x6 = popup_from_any(data.table(testpoints_10[1:2,]))
      x7 = popup_from_any(data.table(testpoints_10[1,]))
      x8 = popup_from_any(data.table(testoutput_ejamit_10pts_1miles$results_bysite)[1:2, ],  column_names = "pop")
      x9 = popup_from_any(data.table(testoutput_ejamit_10pts_1miles$results_bysite)[1, ],  column_names = "pop") # one row, one indicator

    })
  })

  suppressWarnings({
    expect_warning({
      x0 = popup_from_any(testpoints_10,  column_names = "pop is not a column in that dataset")
    })
  })
})
############################################## #

test_that("popup_from_any() coerces non-data-frame objects via as.data.frame()", {
  mat <- matrix(c("A", "B", 1, 2), ncol = 2)
  colnames(mat) <- c("name", "value")

  expect_no_error({
    x <- popup_from_any(mat)
  })

  expect_equal(2, length(x))
  expect_true(all(grepl("name: ", x, fixed = TRUE)))
  expect_true(all(grepl("value: ", x, fixed = TRUE)))
})
############################################## #

if (exists("popup_from_df")) { # will likely deprecate
  test_that("popup_from_df() works but popup_from_any() may replace it", {
    expect_no_error({
      suppressMessages({
        popup_from_df(testpoints_10[1:2,])
        popup_from_df(testoutput_ejamit_10pts_1miles$results_bysite[1:2,],  n = 3)
        x = popup_from_df(testoutput_ejamit_10pts_1miles$results_bysite[1:2,], column_names = names_d, labels = fixcolnames(names_d, "r", "short"))
        # not testing 1 row or 1 indicator cases
      })
    })
    expect_equal(2, length(x))
  })
}
############################################## #

test_that("popup_from_uploadedpoints() works", {
  expect_no_error({
    suppressMessages({
      x = popup_from_uploadedpoints(testpoints_10[1:2,])
      # just one location
      popup_from_uploadedpoints(testpoints_10[1,])
    })
  })
  expect_equal(2, length(x))
})
############################################## #



############################################## #
############################################## #
test_that("mapfast works", {
  expect_no_error({
    # suppressMessages({
    x = mapfast(testpoints_10)
    x
    mapfast(testoutput_ejamit_10pts_1miles$results_bysite, radius = 0.2, column_names = names_d, launch_browser = FALSE)
    mapfast(testoutput_ejamit_10pts_1miles$results_bysite, radius = 0.2, column_names = names_d, labels = fixcolnames(names_d, "r", "short"))
    # but note 0-1 not 0-100 shown for demog percentages this way
    # })
  })
  expect_true("leaflet" %in% class(x))
})

test_that("mapfast works given ejamit() output list not table", {
  suppressWarnings({
    expect_no_error({
      mapfast(testoutput_ejamit_10pts_1miles) # if forgot to specify table $results_bysite
    })
  })
})

test_that("mapfast should handle just 1 indicator!", {
  errmsgjunk = capture.output(
    expect_no_error({
      x = mapfast(testoutput_ejamit_10pts_1miles$results_bysite, radius = 0.2, column_names = "Demog.Index", labels = "Demographic Score", launch_browser = FALSE)
      x
    })
  )
  expect_true('leaflet' %in% class(x))
})
############################################## #

test_that("mapfastej() works", {
  expect_no_error({
    suppressWarnings({
      x = mapfastej(testoutput_ejamit_10pts_1miles$results_bysite)
      y = mapfastej(testoutput_ejamit_10pts_1miles$results_bysite, radius = 3)
    })
  })
  expect_true("leaflet" %in% class(x))
  expect_true("leaflet" %in% class(y))
})
############################################## #

test_that("map_ejam_plus_shp() handles all shapes being dropped as invalid", {
  out <- testoutput_ejamit_fips_counties
  out$results_bysite <- out$results_bysite[1, ]
  out$results_bysite$ejam_uniq_id <- "010039900000"
  out$results_bysite$radius.miles <- 0

  empty_shape <- sf::st_sf(
    ejam_uniq_id = "010039900000",
    geometry = sf::st_sfc(sf::st_geometrycollection(), crs = 4326)
  )

  expect_message({
    x <- map_ejam_plus_shp(
      shp = empty_shape,
      out = out,
      radius_buffer = 0,
      launch_browser = FALSE
    )
  }, "There were 1 invalid polygons.", fixed = TRUE)
  expect_true("leaflet" %in% class(x))
  expect_equal(unlist(x$x$fitBounds[1:4]), c(37, -115, 48, -65))
})
############################################## #

############################################## #

test_that("map_facilities_proxy() works", {
  expect_no_error({
    suppressMessages({
      x = map_facilities_proxy(
        mapfast(testpoints_10[1,]), # only 1 point
        rad = 4,
        popup_vec = popup_from_any(data.frame(
          newinfo = "text",
          other = 1
        ))
      )
    })
  })
  expect_true("leaflet" %in% class(x))

  expect_no_error({
    suppressMessages({
      x = map_facilities_proxy(
        mapfast(testpoints_10[1:2,]),
        rad = 4,
        popup_vec = popup_from_any(data.frame(
          newinfo = c("xyz", "zzz"),
          other = 1:2
        ))
      )
    })
  })
  expect_true("leaflet" %in% class(x))
})

############################################## #

test_that("mapfastej_counties() works", {     # slow

  # getblocksnearby_from_fips() has warnings here
  suppressMessages({
    suppressWarnings({
      junk = capture.output(
        myshapes <- shapes_from_fips(fips_counties_from_state_abbrev("RI")[1])
      )    })
    expect_no_error({
      junk = capture.output({
        suppressWarnings({
          mydat = ejamit(fips = fips_counties_from_statename("Rhode Island")[1], radius = 0, silentinteractive = TRUE)$results_bysite

          x = mapfastej_counties(mydat)
        })
      })
    })
    expect_true("leaflet" %in% class(x))
    expect_true(sf::st_is_valid(myshapes))
  })
})
############################################## #

test_that("mapfastej_counties() keeps each county's color and popup when an invalid site is listed first", {
  # issue #801: the map had fewer shapes than rows, so colors and popups landed on the wrong counties
  bysite <- data.table::copy(testoutput_ejamit_fips_counties$results_bysite)[1:3, ]
  bysite <- rbind(bysite[1, ], bysite) # row 1 will be the invalid site
  bysite[1, names(bysite) := lapply(.SD, function(z) z[NA])]
  bysite$valid <- c(FALSE, TRUE, TRUE, TRUE)
  bysite$pctile.Demog.Index.Supp <- c(NA, 50, 85, 97) # gray, yellow, red for the 3 valid counties
  countynames <- fips2countyname(bysite$ejam_uniq_id[2:4])

  polygons_added <- function(m) {
    m$x$calls[[which(sapply(m$x$calls, function(z) z$method) == "addPolygons")[1]]]$args
  }
  legend_added <- function(m) {
    m$x$calls[[which(sapply(m$x$calls, function(z) z$method) == "addLegend")[1]]]$args[[1]]
  }
  suppressMessages(suppressWarnings({
    x <- mapfastej_counties(bysite)
  }))
  expect_s3_class(x, "leaflet")
  added <- polygons_added(x)
  expect_length(added[[1]], 3)                    # 3 shapes
  expect_identical(unlist(added[[2]]), 2:4)       # each is the row number of its site
  expect_identical(added[[4]]$color, c("#BEBEBE", "#FFFF00", "#FF0000"))
  popups <- added[[5]]
  expect_length(popups, 3)
  for (i in 1:3) {
    expect_true(grepl(paste0("County: ", countynames[i]), popups[i], fixed = TRUE))
  }

  # a column that is not a percentile used to stop, with or without an invalid site
  suppressMessages(suppressWarnings({
    x <- mapfastej_counties(bysite, colorvarname = "ratio.to.avg.Demog.Index.Supp")
    xvalid <- mapfastej_counties(bysite[2:4, ], colorvarname = "ratio.to.avg.Demog.Index.Supp")
  }))
  for (m in list(x, xvalid)) {
    expect_s3_class(m, "leaflet")
    expect_length(polygons_added(m)[[1]], 3)
    expect_length(polygons_added(m)[[4]]$color, 3)
    lgnd <- legend_added(m)
    expect_length(lgnd$colors, 4)
    expect_length(lgnd$labels, 4)
  }
  # the invalid site does not change the colors of the valid counties
  expect_identical(polygons_added(x)[[4]]$color, polygons_added(xvalid)[[4]]$color)
  # the highest of the 3 values is in the top bin (red), the lowest in the bottom bin (gray)
  ratios <- bysite$ratio.to.avg.Demog.Index.Supp[2:4]
  expect_identical(polygons_added(xvalid)[[4]]$color[which.max(ratios)], "#FF0000")
  expect_identical(polygons_added(xvalid)[[4]]$color[which.min(ratios)], "#BEBEBE")
  # the legend shows the same colors that fill the counties, lowest bin first
  for (m in list(x, xvalid)) {
    legendcolors <- as.character(legend_added(m)$colors) # leaflet stores them as class AsIs
    expect_identical(legendcolors, c("#BEBEBE", "#FFFF00", "#FFA500", "#FF0000"))
    expect_true(all(polygons_added(m)[[4]]$color %in% legendcolors))
    expect_identical(polygons_added(m)[[4]]$color[which.max(ratios)], legendcolors[4])
    expect_identical(polygons_added(m)[[4]]$color[which.min(ratios)], legendcolors[1])
  }

  # a row that is not mapped does not move the cutoffs, even if it has a very large score
  outlier <- data.table::copy(bysite)
  outlier$ratio.to.avg.Demog.Index.Supp[1] <- 1e6 # row 1 has no FIPS, so it is not mapped
  suppressMessages(suppressWarnings({
    xoutlier <- mapfastej_counties(outlier, colorvarname = "ratio.to.avg.Demog.Index.Supp")
  }))
  expect_identical(polygons_added(xoutlier)[[4]]$color, polygons_added(xvalid)[[4]]$color)
  expect_identical(as.character(legend_added(xoutlier)$labels), as.character(legend_added(xvalid)$labels))

  # no county that is mapped has a score: a "No data" key, not cutoffs of NA
  nodata <- data.table::copy(outlier)
  nodata$ratio.to.avg.Demog.Index.Supp[2:4] <- NA
  suppressMessages(suppressWarnings({
    xnodata <- mapfastej_counties(nodata, colorvarname = "ratio.to.avg.Demog.Index.Supp")
  }))
  expect_identical(polygons_added(xnodata)[[4]]$color, rep("#808080", 3))
  expect_identical(as.character(legend_added(xnodata)$colors), "#808080")
  expect_identical(as.character(legend_added(xnodata)$labels), "No data")

  # nothing valid to map: NULL and a warning, not an error
  expect_warning(
    expect_warning(xnone <- mapfastej_counties(bysite[1, ]), "no map was drawn"),
    "no valid fips"
  )
  expect_null(xnone)
})
############################################## #
############################################## #

# shapes_from_fips() tests ####

# what if no CENSUS_API_KEY, and different services tried
## see places where it does or does not do this, e.g. :
# if (nchar(Sys.getenv("CENSUS_API_KEY")) == 0) {
#   warning("envt var CENSUS_API_KEY not found - this requires having set up a census api key - see ?tidycensus::census_api_key  ")
# }

ftypes <- c("blockgroups", "tracts", "cities", "counties", "states")
servicetypes <- c("DEFAULT", "tiger", "cartographic")

# ftypes <- "blockgroups"
# servicetypes = "DEFAULT"

for (ftype in ftypes) {

  fips <- get(paste0("testinput_fips_", ftype))

  for (servicetype in servicetypes) {

    test_text <- paste0("if no CENSUS_API_KEY, fipstype=", ftype, ", svc=", servicetype)

    test_that(test_text, {
      fips <- fips
      oldkey <- Sys.getenv("CENSUS_API_KEY")
      Sys.setenv(CENSUS_API_KEY = "")
      expect_no_error({
        if (servicetype == "DEFAULT") {
          suppressWarnings({
            junk <- capture_output({
              x <- shapes_from_fips(fips)
            })
          })
        } else {
          suppressWarnings({
            junk <- capture_output({
              x <- shapes_from_fips(fips,
                                    myservice_blockgroup = servicetype,
                                    myservice_tract = servicetype,
                                    myservice_place = servicetype,
                                    myservice_county = servicetype
              )
            })
          })
        }

        expect_equal(NROW(x), length(fips))
        Sys.setenv(CENSUS_API_KEY = oldkey)
      })
    })
  }
}

############################################## #
############################################## #

test_that("map_blockgroups_over_blocks() works", {
  expect_no_error({
    junk = capture.output({
      y <- plot_blocks_nearby(testpoints_10[5,],
                            radius = 0.5,
                            returnmap = TRUE)
      x = map_blockgroups_over_blocks(y)
    })
  })
  expect_true("leaflet" %in% class(x))
})
############################################## #
test_that("shapes_counties_from_countyfips() works", {
  # Get Counties boundaries via API, to map them
  x = capture_output({
    expect_no_error({
      suppressWarnings({
        myshapes = shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE")[1])
      })
    })
  })
  expect_true(sf::st_is_valid(myshapes))
})
############################################## # ############################################## #
############################################## #
test_that("map_shapes_plot() works", {
  suppressWarnings({
    myshapes = shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE")[1])  # kind of slow so just done once here for tests

    expect_no_error({
      map_shapes_plot(myshapes)
    })
  })
})

test_that("map_shapes_leaflet() keeps popup alignment after dropping empty geometries", {
  # Two shapes: first is empty (simulates a place whose boundary could not be downloaded),
  # second is a real polygon.  The popup for the empty shape must be dropped so that
  # the surviving polygon gets its own correct popup (not the one that belonged to the
  # missing-boundary site).  Covers the fix for issue #267.
  shp <- sf::st_sf(
    FIPS = c("0000001", "0000002"),
    geometry = sf::st_sfc(
      sf::st_as_sfc("POLYGON EMPTY")[[1]],
      sf::st_polygon(list(matrix(c(0, 0, 0, 1, 1, 1, 1, 0, 0, 0), ncol = 2, byrow = TRUE)))
    )
  )
  x <- map_shapes_leaflet(shp, popup = c("missing boundary", "mapped boundary"))
  # map2popups_polygon() finds the addPolygons call regardless of call index
  expect_equal(map2popups_polygon(x), "mapped boundary")

  # Three shapes: empty in the middle – both outer popups must survive in order.
  shp2 <- sf::st_sf(
    FIPS = c("0000001", "0000002", "0000003"),
    geometry = sf::st_sfc(
      sf::st_polygon(list(matrix(c(0, 0, 0, 1, 1, 1, 1, 0, 0, 0), ncol = 2, byrow = TRUE))),
      sf::st_as_sfc("POLYGON EMPTY")[[1]],
      sf::st_polygon(list(matrix(c(2, 2, 2, 3, 3, 3, 3, 2, 2, 2), ncol = 2, byrow = TRUE)))
    )
  )
  x2 <- map_shapes_leaflet(shp2, popup = c("first mapped", "missing boundary", "third mapped"))
  expect_equal(map2popups_polygon(x2), c("first mapped", "third mapped"))

  # When popup count already matches shape count (all non-empty), no filtering needed.
  x3 <- map_shapes_leaflet(shp2, popup = c("already filtered first", "already filtered third"))
  expect_equal(map2popups_polygon(x3), c("already filtered first", "already filtered third"))
})

test_that("map_shapes_leaflet_proxy() keeps popup alignment after dropping empty geometries", {
  # Regression test for issue #267:
  # Previously map_shapes_leaflet_proxy() dropped empty geometries from shapes but
  # did NOT filter the popup vector, causing the remaining polygon to receive the
  # wrong popup (the one that belonged to the missing-boundary site).

  # Case 1: first shape empty, second has a real polygon.
  shp <- sf::st_sf(
    FIPS = c("0000001", "0000002"),
    geometry = sf::st_sfc(
      sf::st_as_sfc("POLYGON EMPTY")[[1]],
      sf::st_polygon(list(matrix(c(0, 0, 0, 1, 1, 1, 1, 0, 0, 0), ncol = 2, byrow = TRUE)))
    )
  )
  base_map <- leaflet::leaflet()
  x <- map_shapes_leaflet_proxy(base_map, shapes = shp,
                                popup = c("missing boundary", "mapped boundary"))
  expect_equal(map2popups_polygon(x), "mapped boundary")

  # Case 2: three shapes, empty in the middle.
  shp2 <- sf::st_sf(
    FIPS = c("0000001", "0000002", "0000003"),
    geometry = sf::st_sfc(
      sf::st_polygon(list(matrix(c(0, 0, 0, 1, 1, 1, 1, 0, 0, 0), ncol = 2, byrow = TRUE))),
      sf::st_as_sfc("POLYGON EMPTY")[[1]],
      sf::st_polygon(list(matrix(c(2, 2, 2, 3, 3, 3, 3, 2, 2, 2), ncol = 2, byrow = TRUE)))
    )
  )
  x2 <- map_shapes_leaflet_proxy(base_map, shapes = shp2,
                                 popup = c("first mapped", "missing boundary", "third mapped"))
  expect_equal(map2popups_polygon(x2), c("first mapped", "third mapped"))

  # Case 3: popup count already matches non-empty shape count – no filtering, no error.
  x3 <- map_shapes_leaflet_proxy(base_map, shapes = shp2,
                                 popup = c("already filtered first", "already filtered third"))
  expect_equal(map2popups_polygon(x3), c("already filtered first", "already filtered third"))
})

test_that("map_shapes_leaflet() and map_shapes_leaflet_proxy() keep per-row colors aligned after dropping empty geometries", {
  # One color per row: the empty middle shape's color must be dropped with it,
  # or the third shape is drawn in the second row's color (#793).
  shp <- sf::st_sf(
    FIPS = c("0000001", "0000002", "0000003"),
    geometry = sf::st_sfc(
      sf::st_polygon(list(matrix(c(0, 0, 0, 1, 1, 1, 1, 0, 0, 0), ncol = 2, byrow = TRUE))),
      sf::st_as_sfc("POLYGON EMPTY")[[1]],
      sf::st_polygon(list(matrix(c(2, 2, 2, 3, 3, 3, 3, 2, 2, 2), ncol = 2, byrow = TRUE)))
    )
  )
  cols <- c("#ff0000", "#808080", "#0000ff")
  polygons_call <- function(mymap) {
    Filter(function(z) identical(z$method, "addPolygons"), mymap$x$calls)[[1]]
  }
  # addPolygons args: 1 polygons, 2 layerId, 3 group, 4 options (which hold color)
  k <- polygons_call(map_shapes_leaflet(shp, color = cols, popup_style = "none"))
  expect_equal(k$args[[2]], c(1L, 3L))
  expect_equal(k$args[[4]]$color, c("#ff0000", "#0000ff"))

  kp <- polygons_call(map_shapes_leaflet_proxy(leaflet::leaflet(), shapes = shp, color = cols, popup = NULL))
  expect_equal(kp$args[[4]]$color, c("#ff0000", "#0000ff"))

  # a single color is kept as is
  k1 <- polygons_call(map_shapes_leaflet(shp, color = "green", popup_style = "none"))
  expect_equal(k1$args[[4]]$color, "green")

  # mapfast() with an NA id, as ejamit() gives an invalid or repeated FIPS code
  m <- suppressWarnings(mapfast(data.frame(ejam_uniq_id = c("10001", NA, "10003"), pop = c(10, 0, 30)),
                                color = cols, popup_style = "none"))
  km <- polygons_call(m)
  expect_equal(km$args[[2]], c(1L, 3L))
  expect_equal(km$args[[4]]$color, c("#ff0000", "#0000ff"))

  # mapfast() with an invalid code that keeps its id, as ejamit() gives "10999"
  # (a real state, no such county) with valid FALSE
  m2 <- suppressWarnings(mapfast(data.frame(ejam_uniq_id = c("10001", "10999", "10003"),
                                            valid = c(TRUE, FALSE, TRUE), pop = c(10, 0, 30)),
                                 color = cols, popup_style = "none"))
  expect_true(inherits(m2, "leaflet"))
  km2 <- polygons_call(m2)
  expect_equal(km2$args[[2]], c(1L, 3L))
  expect_equal(km2$args[[4]]$color, c("#ff0000", "#0000ff"))
})

test_that("mapfast() maps ejamit() FIPS results that include invalid and repeated codes (#793)", {
  x <- suppressWarnings(ejamit(fips = c("10001", "10999", "10003", "10001"),
                               quiet = TRUE, silentinteractive = TRUE))
  # "10999" keeps its id but is invalid; the repeated "10001" is invalid with id NA
  expect_equal(x$results_bysite$ejam_uniq_id, c("10001", "10999", "10003", NA))
  expect_equal(x$results_bysite$valid, c(TRUE, FALSE, TRUE, FALSE))
  polygons_call <- function(mymap) {
    Filter(function(z) identical(z$method, "addPolygons"), mymap$x$calls)[[1]]
  }
  for (input in list(x, x$results_bysite)) {
    m <- suppressWarnings(mapfast(input, popup_style = "none"))
    expect_true(inherits(m, "leaflet"))
    expect_equal(polygons_call(m)$args[[2]], c(1L, 3L))
  }
})
############################################## #

test_that("shapefile upload map path logs no console error (issue #136)", {
  # Regression test for issue #136: uploading a shapefile printed
  #   Error in UseMethod("st_geometry") : no applicable method for 'st_geometry'
  #   applied to an object of class "SpatialPolygonsDataFrame" ...
  # even though the map still rendered. The app's SHP branch had coerced the uploaded
  # polygons to sp, and map_shapes_leaflet_proxy() calls sf::st_is_empty() inside a
  # try(), which has no sp method - so the error was printed but not raised.
  # Note this checks the message stream, not expect_error(), because the message is
  # exactly what the user saw and nothing actually stops.

  ## d_uploads built the same way the SHP branch of app_server() builds it
  d_uploads <- testinput_shapes_2 %>%
    dplyr::select(-any_of(c("valid", "invalid_msg"))) %>%
    sf::st_zm()
  expect_s3_class(d_uploads, "sf")

  ## what the app does now: sf all the way through, nothing printed
  console_sf <- capture.output(type = "message", suppressWarnings(
    x <- map_shapes_leaflet_proxy(
      leaflet::leaflet(),
      shapes = d_uploads,
      popup = popup_from_df(d_uploads %>% sf::st_drop_geometry())
    )
  ))
  expect_false(any(grepl("st_geometry|Error", console_sf)))
  expect_s3_class(x, "leaflet")

  ## and what it used to do, to show this test would have caught the bug.
  ## (skipped if some future sf handles Spatial objects here, leaving nothing to regress against)
  skip_if_not_installed("sp")
  d_uploads_sp <- suppressWarnings(sf::as_Spatial(d_uploads))
  skip_if_not(inherits(try(sf::st_is_empty(d_uploads_sp), silent = TRUE), "try-error"),
              "sf now handles Spatial objects in st_is_empty(), so the issue #136 error is moot")
  console_sp <- capture.output(type = "message", suppressWarnings(
    map_shapes_leaflet_proxy(
      leaflet::leaflet(),
      shapes = d_uploads_sp,
      popup = popup_from_df(sf::st_drop_geometry(d_uploads_sp))
    )
  ))
  expect_match(paste(console_sp, collapse = " "), "st_geometry")
})
############################################## #

test_that("app_server SHP map path does not coerce uploaded shapes to sp (issue #136)", {
  ## The fix for issue #136 is a line inside app_server(), which these unit tests cannot
  ## call, so check the SOURCE of that branch instead. Inspecting R/app_server.R only works
  ## from the source tree (devtools/pkgload), not under R CMD check of the installed
  ## package, so skip visibly there - same approach as test-shiny-1-14-compat.R
  app_server_path <- testthat::test_path("../../R/app_server.R")
  skip_if_not(file.exists(app_server_path),
              "R source not available (installed-package check); source-inspection test runs only from the source tree")
  app_server_source <- paste(readLines(app_server_path, warn = FALSE), collapse = "\n")

  ## just the leafletProxy() SHP branch, from the "SHP" test up to the next branch
  shp_block <- sub(
    '(?s)^.*\\} else if \\("SHP" %in% current_upload_method\\(\\)\\) \\{(.*?)\\} else if \\(.*$',
    "\\1", app_server_source, perl = TRUE
  )
  expect_false(identical(shp_block, app_server_source)) # i.e., the branch was found
  expect_match(shp_block, "map_shapes_leaflet_proxy", fixed = TRUE)
  expect_match(shp_block, "sf::st_drop_geometry(", fixed = TRUE)

  ## map_shapes_leaflet_proxy() calls sf::st_is_empty() on these shapes, and that has no
  ## method for sp objects, so nothing in this branch may convert the uploaded shapes to sp.
  ## (mentioning it in a comment is fine, so drop comments before checking)
  shp_code_only <- sub("#.*$", "", strsplit(shp_block, "\n")[[1]])
  expect_false(any(grepl("as_Spatial", shp_code_only, fixed = TRUE)))
})
############################################## #

test_that("map_shapes_mapview() if mapview pkg available works", {
  junk = capture_output({
    suppressWarnings({
      myshapes = shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE")[1])  # kind of slow so just done once here for tests
    })
  })
  # myshapes = shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE")[1])
  skip_if_not_installed("mapview")
  # requires mapview pkg be attached by setup.R in tests folders
  expect_no_error({
    suppressWarnings({
      require(mapview)
      # warns if package mapview not yet attached
      x = map_shapes_mapview(myshapes)
    })
  })
  expect_true('mapview' %in% class(x))
})
############################################## #
test_that("shapes_blockgroups_from_bgfips() works", {
  junk = capture_output({

    expect_no_error({
      x = shapes_blockgroups_from_bgfips()
    })
  })
  expect_true(sf::st_is_valid(x))
  expect_true("sf" %in% class(x))
})
############################################## #
test_that("mapfast_gg() works", {
  testthat::skip_if_not_installed("maps")
  withr::local_package("maps")

  expect_no_error({
    x = mapfast_gg(testpoints_10)
    x
  })
  expect_true('ggplot' %in% class(x))
})
############################################## # ############################################## #

test_that("map_ejam_plus_shp() popups use each site's row number when an invalid site is listed first", {
  # issue #801: with site 1 invalid, the popups of sites 2 and 3 said "Site 1" and "Site 2"
  out <- testoutput_ejamit_shapes_2
  bysite <- data.table::copy(out$results_bysite)
  bysite <- rbind(bysite[1, ], bysite)
  bysite$ejam_uniq_id <- 1:3
  bysite$valid <- c(FALSE, TRUE, TRUE)
  out$results_bysite <- bysite
  good <- sf::st_geometry(testinput_shapes_2)
  shp <- sf::st_sf(ejam_uniq_id = 1:3, geometry = c(good[1], good[1:2]))
  junk <- capture_output({
    suppressMessages(suppressWarnings({
      x <- map_ejam_plus_shp(shp = shp, out = out, radius_buffer = 0, launch_browser = FALSE, popup_style = "full")
    }))
  })
  maptext <- paste(unlist(x$x$calls), collapse = " ")
  expect_true(grepl("Site 2", maptext, fixed = TRUE))
  expect_true(grepl("Site 3", maptext, fixed = TRUE))
  expect_false(grepl("Site 1", maptext, fixed = TRUE))
})
############################################## #
