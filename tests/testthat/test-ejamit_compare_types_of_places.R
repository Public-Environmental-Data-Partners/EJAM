

# could add tests here to check
# validstats, 
# ratiostats,
# results_bytype$valid, 
# results_bytype$sitecount,
# results_overall$valid, 
# results_overall$sitecount, 
# etc. ***



################################################################# #
test_that("ejamit_compare_types_of_places works", {
  
  expect_no_error({
    
    # slow
    suppressWarnings({
      suppressMessages({
        cat("running ejamit_compare_types_of_places() to test it...\n")
        
        junk <- capture_output({
          
          out <- ejamit_compare_types_of_places(
            testpoints_10[1:3, ], radius = 1,
            typeofsite = c("A", "B", "B")
          )
          
        })
      })
    })
    
  })
  
  expect_equal(
    names(out),
    c("types", "sitecount_bytype", "results_bytype", "results_overall", 
      "ejam_uniq_id", "typeofsite", "results_bysite", "longnames",
      'validstats', 'ratiostats')
  )
  expect_equal(
    out$types,
    c("A", "B")
  )
  expect_identical(
    out$sitecount_bytype,
    1:2
  )
  # confirms fixed state assignments for ejamit_compare_types_of_places()
  expect_equal(out$results_bysite$statename, state_from_latlon(testpoints_10$lat[1:3], testpoints_10$lon[1:3])$statename)
})
############################################################ #
test_that("works if only 1 point", {
  pts1 <- data.frame(testpoints_10[1,])
  
  expect_no_error({
    junk <- capture_output({
      out <- ejamit_compare_types_of_places(pts1, typeofsite = 'A')   
    })
  })
  expect_equal(names(out),
               c("types", "sitecount_bytype", "results_bytype", "results_overall", 
                 "ejam_uniq_id", "typeofsite", "results_bysite", "longnames", 
                 "validstats", "ratiostats")
               )
  expect_equal(NROW(out$results_bysite), 1)
  
})
############################################################ #
test_that("ejamit_compare_types_of_places error if type of place not provided", {
  expect_error({ # need to provide type for each place
    junk <- capture_output({
      ejamit_compare_types_of_places(testpoints_10)
    })
  })
})
############################################################ #
test_that("a type whose sites are all invalid gets NA results instead of stopping (issue #801)", {

  # every site of type A is invalid, and type A is listed first.
  # fips is used without sitepoints, which also used to stop.
  expect_warning({
    junk <- capture_output({
      suppressMessages({
        out <- ejamit_compare_types_of_places(
          fips = c("99999", "10999", "10001", "10003"),
          typeofsite = c("A", "A", "B", "B")
        )
      })
    })
  }, "No site could be analyzed for 1 of the 2 types")

  expect_equal(out$types, c("A", "B"))
  expect_identical(out$sitecount_bytype, c(2L, 2L))
  expect_equal(out$typeofsite, c("A", "A", "B", "B"))

  # one row per input site, in input order, with the invalid sites marked
  expect_equal(NROW(out$results_bysite), 4)
  expect_equal(out$results_bysite$ejam_uniq_id, c(NA, "10999", "10001", "10003"))
  expect_equal(out$results_bysite$valid, c(FALSE, FALSE, TRUE, TRUE))
  expect_equal(out$results_bysite$invalid_msg[1:2], c("invalid FIPS", "invalid FIPS"))
  expect_equal(out$results_bysite$pop[1:2], c(0, 0))
  expect_true(all(is.na(out$results_bysite$pctlowinc[1:2])))
  expect_true(all(out$results_bysite$pop[3:4] > 0))

  # one row per type, with NA results for the type that has no valid sites
  expect_equal(NROW(out$results_bytype), 2)
  expect_equal(out$results_overall$typeofsite, c("A", "B"))
  expect_equal(out$results_bytype$valid, c(0, 2))
  expect_equal(out$results_bytype$pop[1], 0)
  expect_true(is.na(out$results_bytype$pctlowinc[1]))
  expect_false(is.na(out$results_bytype$pctlowinc[2]))
  expect_equal(out$validstats$valid, c(0, 2))
  expect_equal(out$validstats$pctofallpop, c(0, 100))
  expect_true(length(out$longnames) > 0)

  # type B has the same results as when it is analyzed on its own
  junk <- capture_output({
    suppressMessages({
      suppressWarnings({
        outB <- ejamit_compare_types_of_places(fips = c("10001", "10003"), typeofsite = c("B", "B"))
      })
    })
  })
  expect_equal(out$results_bytype$pop[2], outB$results_bytype$pop[1])
  expect_equal(out$results_bysite$pop[3:4], outB$results_bysite$pop)
})
############################################################ #
test_that("a failed analysis of a type that has valid sites is not reported as invalid sites", {

  # Type A has a valid FIPS, but its analysis fails (as a failed download would make it fail).
  # That must stop with the reason, not come back as an invalid site with zero population.
  real_ejamit <- ejamit
  testthat::local_mocked_bindings(
    ejamit = function(sitepoints = NULL, fips = NULL, shapefile = NULL, ...) {
      if (any(fips %in% "10005")) {stop("Cannot download boundaries")}
      real_ejamit(sitepoints = sitepoints, fips = fips, shapefile = shapefile, ...)
    }
  )
  expect_error({
    junk <- capture_output({
      suppressMessages({
        suppressWarnings({
          ejamit_compare_types_of_places(fips = c("10005", "10001"), typeofsite = c("A", "B"))
        })
      })
    })
  }, "analysis failed for the type of site 'A'.*Cannot download boundaries")

  # If ejamit() returns NULL for a type with a valid FIPS, it found no blocks, and says so for that site.
  testthat::local_mocked_bindings(
    ejamit = function(sitepoints = NULL, fips = NULL, shapefile = NULL, ...) {
      if (any(fips %in% "10005")) {return(NULL)}
      real_ejamit(sitepoints = sitepoints, fips = fips, shapefile = shapefile, ...)
    }
  )
  expect_warning({
    junk <- capture_output({
      suppressMessages({
        out <- ejamit_compare_types_of_places(fips = c("99999", "10005", "10001"), typeofsite = c("A", "A", "B"))
      })
    })
  }, "no residents found at any valid site")
  expect_equal(out$results_bysite$valid, c(FALSE, FALSE, TRUE))
  expect_equal(out$results_bysite$invalid_msg[1], "invalid FIPS")
  expect_true(grepl("no block centroids", out$results_bysite$invalid_msg[2]))
  expect_equal(out$results_bysite$pop[1:2], c(0, 0))
})
############################################################ #
test_that("a failed download of boundaries is not reported as a place with no residents", {

  # This fails at the downloader, not at ejamit(). shapes_from_fips() turns a download error into
  # a warning and an empty shape, and ejamit() then returns NULL, just as when it finds no blocks.
  testthat::local_mocked_bindings(
    offline_cat = function(...) FALSE, # so it gets as far as the download, with or without a connection
    shapes_tract_from_tractfips = function(...) stop("Timeout was reached")
  )

  # the warning from shapes_from_fips() keeps its wording, and now carries the reason
  w <- tryCatch(shapes_from_fips("10001040100"), warning = function(w) w)
  expect_s3_class(w, "ejam_boundary_download_failed")
  expect_s3_class(w, "warning")
  expect_match(conditionMessage(w), "Error in downloading some shapefile data from API", fixed = TRUE)
  expect_equal(w$download_error, "Timeout was reached")

  # Type B is one valid tract, and its boundary cannot be downloaded: stop and say why,
  # instead of a row with zero population.
  expect_error({
    junk <- capture_output({
      suppressMessages({
        suppressWarnings({
          ejamit_compare_types_of_places(fips = c("10001", "10001040100"), typeofsite = c("A", "B"), radius = 0.1)
        })
      })
    })
  }, "analysis failed for the type of site 'B'.*boundaries could not be downloaded.*Timeout was reached")

  # Type A is a county, which has results, and a tract whose boundary cannot be downloaded:
  # the comparison finishes, with a warning that gives the reason.
  expect_warning({
    junk <- capture_output({
      suppressMessages({
        out <- ejamit_compare_types_of_places(fips = c("10001", "10001040100", "10003"),
                                              typeofsite = c("A", "A", "B"), radius = 0.1)
      })
    })
  }, "Boundaries could not be downloaded for some sites of these types.*A \\(Timeout was reached\\)")
  expect_equal(out$results_bysite$valid, c(TRUE, FALSE, TRUE))
  expect_true(grepl("boundaries not obtained", out$results_bysite$invalid_msg[2]))
  expect_true(all(out$results_bysite$pop[c(1, 3)] > 0))
})
############################################################ #
test_that("it stops with a clear message if no site of any type is valid, or no sites are given", {
  expect_error({
    junk <- capture_output({
      suppressMessages({
        suppressWarnings({
          ejamit_compare_types_of_places(fips = c("99999", "99998"), typeofsite = c("A", "B"))
        })
      })
    })
  }, "None of the sites could be analyzed")
  expect_error(
    ejamit_compare_types_of_places(typeofsite = "A"),
    "sitepoints, fips, or shapefile must be provided"
  )
})
############################################################ #
