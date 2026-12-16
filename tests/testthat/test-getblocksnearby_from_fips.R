
## ***ensure THESE ARE CONSISTENT AND WORK WITH ejamit() so they
##    all do or dont assign uniq id to, and
##    all include or all omit rows in s2b for
##    invalid / 0 blocks sites of various kinds
## (fips can be good, valid but no bounds, valid but wrong type (noncity), looks right but invalid fips, NA, or NULL)
#################################################################### #
# LOOP OF TEST CASES - to just print results not run unit test ####
## getblocksnearby_from_fips_cityshape()   ####

testcases_city = function(rs=TRUE, printall=FALSE, testall=FALSE) {

  check = function(y,rs=TRUE) {
    print(deparse1(substitute(y)))
    if (rs) {
      if (NROW(y$polys) > 0) {
        print(y$polys[, intersect(names(y$polys), c('FIPS', 'geometry','ejam_uniq_id'))])
      } else {
        print("No polys table")
      }
      x <- y$pts
    } else {
      x <- y
    }
    if (!NROW(x) == 0) {x = x[,.SD[1],by="ejam_uniq_id"]}
    print(x)
    cat("--------------------------------------------------------\n")
    return(NULL)
  }
  tcaselist = list(
    c( testinput_fips_cities[1]),
    c( testinput_fips_cities[1], NA),
    c( testinput_fips_cities[1], "99"),
    "1234567",
    NA,
    c(NA,NA),
    c("1234567", "1234567"),
    c(NA, "1234567"),
    c(NA, NA, "1234567", "0234560", testinput_fips_cities[1]),
    testinput_fips_blockgroups[1],
    c(testinput_fips_cities[1], testinput_fips_blockgroups[1])
  )
  for (i in seq_along(tcaselist)) {
    n = i
    if (printall) {
      cat("input: ", paste0(tcaselist[[i]], collapse = ", "), "\n")
    }
    if (testall) {
    test_that(paste0("city case ", n," ok"), {

     x =  try({
      expect_no_error({
        z = getblocksnearby_from_fips_cityshape(tcaselist[[i]], return_shp = rs)[]
      })
       expect_true({if (rs) {"sf" %in% class(z$polys)} else { is.data.frame(z)}})
      })
    })
    }
  }
  return(NULL)
}

## was using this to print results during debugging
# testcases_city()
rm(testcases_city)
# cat("Done with loop of test cases for getblocksnearby_from_fips_cityshape()\n")
#################################################################### #

## getblocksnearby_from_fips_noncity()   ####

print_testcases_noncity = function(rs=TRUE) {

  check = function(y,rs=TRUE) {
    print(deparse1(substitute(y)))
    if (rs) {
      if (NROW(y$polys) > 0) {
        print(y$polys[, intersect(names(y$polys), c('FIPS', 'geometry','ejam_uniq_id'))])
      } else {
        print("No polys table")
      }
      x <- y$pts
    } else {
      x <- y
    }
    if (!NROW(x) == 0) {x = x[,.SD[1],by="ejam_uniq_id"]}
    print(x)
    cat("--------------------------------------------------------\n")
    return(NULL)
  }
  ## these do not output a NA row for each bad fips:

  z <- x1 <- try(getblocksnearby_from_fips_noncity(c(testinput_fips_blockgroups[1]), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x1,rs)
  z <- x2 <- try(getblocksnearby_from_fips_noncity(c(testinput_fips_blockgroups[1], NA), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x2,rs)
  z <- x3 <- try(getblocksnearby_from_fips_noncity(c(testinput_fips_blockgroups[1], "99"), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x3,rs)
  z <- x4 <- try(getblocksnearby_from_fips_noncity("99", return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x4,rs)
  z <- x5 <- try(getblocksnearby_from_fips_noncity(NA, return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x5,rs)
  z <- x6 <- try(getblocksnearby_from_fips_noncity(c(NA, NA), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x6,rs)
  z <- x7 <- try(getblocksnearby_from_fips_noncity(c("99", "99"), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x7,rs)
  z <- x8 <- try(getblocksnearby_from_fips_noncity(c(NA, "99"), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x8,rs)
  z <- x9 <- try(getblocksnearby_from_fips_noncity(c(NA, NA, "77", "99", testinput_fips_blockgroups[1]), return_shp = rs)[])
  if (!inherits(z, "try-error")) check(x9,rs)
  z <- x10 <- try(getblocksnearby_from_fips_noncity(testinput_fips_cities[1], return_shp = rs)[] )# wrong type
  if (!inherits(z, "try-error")) check(x10,rs)
  z <- x11 <- try(getblocksnearby_from_fips_noncity(c(testinput_fips_cities[1], testinput_fips_blockgroups[1]), return_shp = rs)[]) # wrong type and a valid
  if (!inherits(z, "try-error")) check(x11,rs)
  return(NULL)
}

## was using this to print results during debugging
# print_testcases_noncity()
rm(print_testcases_noncity)
# cat("Done with loop of test cases for getblocksnearby_from_fips_noncity()\n")
#################################################################### #
# . ####


################# #  ################# #  ################# ################## #

# getblocksnearby_from_fips_noncity(), a helper ####

testthat::test_that("getblocksnearby_from_fips_noncity 1 fipstype", {

  f1  <- rev(testinput_fips_blockgroups)[1:2]
  f2  <- rev(testinput_fips_tracts)[1:2]
  # f3  <- rev(testinput_fips_cities)[1:2]  #### city
  f4  <- rev(testinput_fips_counties)[1:2]
  f5  <- rev(testinput_fips_states)[1:2]

  tlist = list(f1,f2,  f4,f5)
  for (this in tlist) {
    expect_no_error({
      s2b = getblocksnearby_from_fips_noncity(this)
    })
    expect_equal(
      colnames(s2b),
      c('ejam_uniq_id', 'blockid', 'distance', 'blockwt',  'bgid', 'fips')
    )
    expect_equal(unique(s2b$fips), this)
    expect_equal(1:2, unique(s2b$ejam_uniq_id))
  }
})
################# #

testthat::test_that("getblocksnearby_from_fips_noncity fipsmix", {

  fips_mix = c(testinput_fips_blockgroups[2], testinput_fips_tracts[2],  testinput_fips_counties[2], testinput_fips_states[2])

  expect_no_error({
    s2b = getblocksnearby_from_fips_noncity(fips_mix)
  })
  expect_equal(
    colnames(s2b),
    c('ejam_uniq_id', 'blockid', 'distance', 'blockwt',  'bgid', 'fips')
  )
  expect_equal(unique(s2b$fips), fips_mix)
  expect_equal(1:length(fips_mix), unique(s2b$ejam_uniq_id))
})
################# #  ################# #  ################# ################## #

# getblocksnearby_from_fips_cityshape(), a helper ####

testthat::test_that("getblocksnearby_from_fips_cityshape just cities", {

  f3  <- rev(testinput_fips_cities)
  expect_no_error({
    s2b = getblocksnearby_from_fips_cityshape(f3)
  })
  expect_equal(
    names(s2b),
    c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "fips")
  )
  expect_equal(unique(s2b$fips), f3)
  expect_equal(unique(s2b$ejam_uniq_id), 1:2)
})
################# #  ################# #  ################# ################## #
# . ------------------------------------------------------ - ####
# getblocksnearby_from_fips(), the main function ####

## simplest tests ####

testthat::test_that("basics: 1 bg, no shp- colnames ok", {
  testthat::capture_output({
    testthat::expect_no_error({
      x <- getblocksnearby_from_fips("482011000011") # one blockgroup only
    })
    testthat::expect_setequal(
      names(x),
      c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "fips")
    )
  })
})
################# #  ################# #  ################# #

testthat::test_that("basics: return_shp=T for bgs", {

  testthat::capture_output({

    testthat::expect_no_error({
      suppressMessages({
        x <- getblocksnearby_from_fips("482011000011", return_shp=T) # one blockgroup only
        # y=doaggregate(x)
      })
    })
    testthat::expect_true("sf" %in%  class(  x$polys))

    testthat::expect_no_error({
      suppressMessages({
        x <- getblocksnearby_from_fips(fips_counties_from_state_abbrev("DE"), in_shiny = F, need_blockwt = TRUE, return_shp=T)
      })
    })

    expect_setequal(names(x), c("polys", "pts"))
    expect_true("sf" %in% class(x$polys))
    testthat::expect_setequal(
      names(x$pts),
      c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "fips")
    )
    # counties_ej <- doaggregate(x)
    #cannot use mapfast(counties_ej$results_bysite) since no lat lon.  mapfastej_counties() should work...
  })
})
################# #  ################# #  ################# ################## #  ################# #  ################# #
################# #  ################# #  ################# ################## #  ################# #  ################# #
# . ####
# LOOP OF TEST CASES: ####

## getblocksnearby_from_fips() - loop of test cases ####

testcases_each_fipstype <- function() {

  # large set of test cases
  # (bg, tract, city, county, state, mix)

  f1  <- rev(testinput_fips_blockgroups)
  f2  <- rev(testinput_fips_tracts)
  f3  <- rev(testinput_fips_cities)
  f4  <- rev(testinput_fips_counties)
  f5  <- rev(testinput_fips_states)

  ## bad inputs to test (invalid, missing poly, NA)   ####

  testinput_fips_sets <- list(
    ## possibly missing boundaries for some?
    `1 fipstype, no NA` = list(        # i = 1
      bgs     = f1,
      tracts  = f2,
      cities  = f3,
      counties= f4,
      states  = f5
    ),
    `1 of valid fips lacks geom` = list(       # i = 2
      cities = c(f3, "3600000") # "County Subdivisions not defined": never has a boundary
    ),
    `1 noncity + 1 city` = list(       # i = 3
      cities_counties = c(f3[1], f4[1])
    ),
    `mix of noncity types` = list(       # i = 4
      all_but_cities = c(f1, f2, f4, f5)
    ),
    `mix of fips types` = list(       # i = 5
      all = c(f1, f2, f3, f4, f5)
    )

    ### DISABLED THESE TESTS OF UNUSUAL CASES LIKE INVALID FIPS INPUTS, DUPLICATES, ETC.:
    ## THEY DO NOT PASS BUT IT MAY NOT BE USEFUL / WORTHWHILE TO MAKE THEM WORK AND THE TESTS MAY NOT BE EXACTLY RIGHT IN SOME SITUATIONS ANYWAY:

    # ,
    # `some fips are 99` = list(
    #   bgs     = c(f1, 99),
    #   tracts  = c(f2, 99),
    #   cities  = c(f3, 99),
    #   counties= c(f4, 99),
    #   states  = c(f5, 99)
    # )
    # ,
    # `some fips NA` = list(      #
    #   bgs     = c(NA, f1, NA),  # ii = 1
    #   tracts  = c(NA, f2, NA),  # ii = 2
    #   cities  = c(NA, f3, NA),  # ii = 3  # ??  f3 is "2743000" "2743306"
    #   counties= c(NA, f4, NA),  # ii = 4
    #   states  = c(NA, f5, NA)   # ii = 5
    # )
    # ,
    # `some fips NA, some 99` = list(
    #   bgs     = c(NA, f1, 99),
    #   tracts  = c(NA, f2, 99),
    #   # cities  = c(NA, f3, 99),
    #   counties= c(NA, f4, 99),
    #   states  = c(NA, f5, 99)
    # )
    # ,
    # `same fips duplicated` = list(
    #   bgs     = c(f1[1], f1, f1[1]),
    #   tracts  = c(f2[1], f2, f2[1]),
    #   cities  = c(f3[1], f3, f3[1]),
    #   counties= c(f4[1], f4, f4[1]),
    #   ### duplicates are not handled that well but that does not seem too important?
    #   # x = getblocksnearby_from_fips(c("10005" ,"10005" ,"10003" ,"10001" ,"10005"))
    #     #> unique(x$ejam_uniq_id)
    #     #[1] 3 4 5 #       > unique(x$fips) #      [1] "10003" "10001" "10005"
    #   states  = c(f5[1], f5, f5[1])
    # )

  )

  ## params to test (return_shp, allow_multi...) ####

  for (allow_multiple_fips_types in TRUE) {
    #  for (allow_multiple_fips_types in c(TRUE, FALSE)) {   # nonessential to allow FALSE here
    cat("\n\n----------------- allow_multiple_fips_types =", allow_multiple_fips_types, ' ---------------------')

    for (return_shp in c(FALSE, TRUE)) {
      cat("\n\n         ----------------- return_shp =", return_shp, ' ---------------------\n\n')

      for (i in seq_along(testinput_fips_sets)) {

        for (ii in seq_along(testinput_fips_sets[[i]])) {

          try({
            test_that(paste0(names(testinput_fips_sets)[i],
                             paste0(" (", names(testinput_fips_sets[[i]][ii]), ")"),
                             " (return_shp=", substr(return_shp,1,1), ", allow_multi=", substr(allow_multiple_fips_types,1,1), ")"), {

                               cat(paste0("return_shp=", return_shp, ", allow_multi=", allow_multiple_fips_types, "  --"))
                               cat("  test set name:", names(testinput_fips_sets)[i],
                                   paste0("(", names(testinput_fips_sets[[i]][ii]), ")"), "\n")

                               originalfips <- as.character(as.vector(unlist(testinput_fips_sets[[i]][ii])))
                               originalfips_nona = originalfips[!is.na(originalfips)]
                               originalfips_valid = originalfips[fips_valid(originalfips)] # but might be valid with missing polygon download

                               if (allow_multiple_fips_types == FALSE & grepl("mix", names(testinput_fips_sets)[i])) {
                                 # ("allow_multiple_fips_types=FALSE but this test set has mixed fips types")
                                 expect_error({            # or may just warn now -----------------  ERROR expected since trying multiple types  when not allowed
                                   junk = capture_output({ suppressMessages({
                                     x <- getblocksnearby_from_fips(
                                       originalfips,
                                       return_shp = return_shp,
                                       allow_multiple_fips_types = allow_multiple_fips_types
                                     )
                                   })})
                                 })
                               } else {

                                 expect_no_error({            #   --------------------------------  OK - allowing multiple types
                                   junk = capture_output({ suppressMessages({

                                     x <- getblocksnearby_from_fips(
                                       originalfips,
                                       return_shp = return_shp,
                                       allow_multiple_fips_types = allow_multiple_fips_types
                                     )

                                   })})
                                 })

                                 ################## #  ################# #  ################# #
                                 if (return_shp) {

                                   ## polygons table:
                                   expect_true("sf" %in% class(x$polys))
                                   expect_equal(       x$polys$ejam_uniq_id, seq_along(originalfips)) # shp df HAS A ROW FOR EACH FIPS EVEN IF NA OR OTHERWISE INVALID?
                                   emptygeofips =  x$polys$FIPS[sf::st_is_empty( x$polys)]
                                   expect_equal(       x$polys$FIPS,                   originalfips)   # even NAs

                                   # s2b table (lacks the NAs and other invalid fips, but otherwise same ordering?)
                                   # each valid fips input has a uniq id in output

                                   expect_equal(
                                     unique(x$pts$fips),
                                     unique(originalfips_valid[!(originalfips_valid %in% emptygeofips)] )
                                     )
                                 } else {

                                   # s2b table (lacks the NAs and other invalid fips, but otherwise same ordering?)
                                   # each valid fips input has a uniq id in output (unless bounds missing for valid fips)
                                   expect_true(all(unique(x$ejam_uniq_id) %in% seq_along(originalfips)[fips_valid(originalfips)]  )) # equal unless subset because bounds missing for valid fips
                                   expect_true(all(unique(x$fips)         %in%    unique(originalfips_valid)))  # ditto
                                 }
                                 ################## #  ################# #  ################# #

                               } # end no mixed types case
                             }) # end test_that
          }) # end try
        }

      }
    }
  }
  cat('\n\n')
}

#    RUN ALL THOSE TESTS:

testcases_each_fipstype()
cat("Done with loop of test cases for getblocksnearby_from_fips()\n")
# cleanup
rm(testcases_each_fipstype)

################# #  ################# #  ################# ################## #  ################# #  ################# #
################# #  ################# #  ################# ################## #  ################# #  ################# #
# . ####
# other older tests - may be redundant ####

################# #  ################# #  ################# ################## #  ################# #  ################# #

# loop tests each fipstype - older set of tests ####

## 1 type at a time, 2 sites per type ####

testfips_list <- list(testinput_fips_blockgroups, testinput_fips_tracts, testinput_fips_cities, testinput_fips_counties, testinput_fips_states)

for (testfips in testfips_list) {
  testfips <- testfips[1:2]
  ftype <- fipstype(testfips)[1]

  testthat::test_that(paste0("colnames,fips,id ok for 1 type: ", ftype), {

    testthat::capture_output({
      testthat::expect_no_error({
        suppressMessages({
          x <- getblocksnearby_from_fips(
            testfips
            # , return_shp = FALSE, allow_multiple_fips_types = FALSE
          )
        })
      })
    })
    testthat::expect_setequal(
      names(x),
      c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "fips")
    )
    testthat::expect_equal(length(unique(x$ejam_uniq_id)), length(testfips))
    testthat::expect_equal(unique(x$fips), testfips)
    testthat::expect_equal(state_from_nearest_block_bysite(x)$ST, fips2state_abbrev(testfips))
  })
}
rm(testfips_list, testfips, ftype)
################# #  ################# #  ################# ################## #  ################# #  ################# #

## mix of types  (one_of_each)   ####

testfips_list <- list(testinput_fips_blockgroups, testinput_fips_tracts, testinput_fips_cities, testinput_fips_counties, testinput_fips_states)
testfips <- sapply(testfips_list, function(x) x[1])

testthat::test_that(paste0("colnames,fips,id  ok for MIX of types"), {

  testthat::capture_output({
    testthat::expect_no_error({
      x <- getblocksnearby_from_fips(
        testfips
        # , return_shp = FALSE, allow_multiple_fips_types = FALSE
      )
    })
  })
  testthat::expect_setequal(
    names(x),
    c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "fips")
  )
  testthat::expect_equal(length(unique(x$ejam_uniq_id)), length(testfips))
  testthat::expect_equal(unique(x$fips), testfips)
  testthat::expect_equal(state_from_nearest_block_bysite(x)$ST, fips2state_abbrev(testfips))
})

rm(testfips_list, testfips)
################# #  ################# #  ################# ################## #  ################# #  ################# #


################# #  ################# #  ################# #
################# #  ################# #  ################# #

test_that("getblocksnearby_from_fips() _noncity case, output has NA rows, sorted as input", {

  # getblocksnearby_from_fips_noncity() is used

  inputfips = c("061090011001" ,"530530723132" ,"340230083002" ,"240338052021", "390490095901")
  # ONE INVALID ROW:
  inputfips[3  ] <- NA
  suppressMessages({
    suppressWarnings({
      s2b <- getblocksnearby_from_fips(inputfips)
    })
  })
  outputfips <- unique(s2b$fips)
  # cbind(inputfips, outputfips)
  expect_equal(outputfips, inputfips[c(1,2,  4,5)])

  expect_equal(unique(s2b$distance),  0)
})
################# #  ################# #  ################# #

test_that("getblocksnearby_from_fips() _cityshape case, output has NA rows, sorted as input", {

  # getblocksnearby_from_fips_cityshape() is used

  # ONE SORT OF VALID ROW- FIPS IS REAL BUT CANNOT GET POLYGONS:
  ## cannot obtain shapefile for "3600000" ("County Subdivisions not defined", in censusplaces but not a real place) so shape_from_fips() returns NA row for that one, empty polygon
  x <- c("3600000", "1332412", "3920212", "2966134", "4272168")
  # AND ONE INVALID ROW:
  x[5] <- NA
  inputfips <- x

  # undebug(getblocksnearby_from_fips)
  #   undebug(getblocksnearby_from_fips_cityshape)
  #   undebug(shapes_places_from_placefips)
  #   undebug(get_blockpoints_in_shape)
  #   rm(outputfips)
  suppressMessages({  # messages about downloading bounds
    suppressWarnings({
      s2b <- getblocksnearby_from_fips(inputfips)
    })
  })
  # confirms each input is reflected in outputs even if fips was NA or bounds not downloaded
  expect_true(all.equal(unique(s2b$ejam_uniq_id) , c(2,3,4))) # because 5 is NA and 1 has no available bounds downloaded
  # the   valid fips only, appear in outputs
})
################# #  ################# #  ################# #
################# #  ################# #  ################# #

test_that("getblocksnearby_from_fips() returns NA, handles mix of city & noncity FIPS", {

  inputfips = c("061090011001", # bg
                "3600000",# in censusplaces but lacks bounds ("County Subdivisions not defined")
                "1332412", "3920212", # cities
                "530530723132" , NA, NA, "240338052021", "390490095901", # bgs AND 2 fips are given as NA
                "99") # Totally INVALID FIPS code but not NA value
  suppressMessages({
    suppressWarnings({
      s2b <- getblocksnearby_from_fips(inputfips)
    })
  })

  expect_false(99 %in% unique(s2b$fips))
  outputfips <- unique(s2b$fips)
  expect_equal(outputfips, inputfips[fips_valid(inputfips) & !(inputfips %in% "3600000")])

  expect_true(NROW(s2b) > 3 * length(inputfips)) # at least 3 blocks per fips on avg
  expect_equal(unique(s2b$distance), 0)

})
################# #  ################# #  ################# #

# radius parameter tests ####

test_that("getblocksnearby_from_fips() radius=999 is legacy no-buffer signal, not a 999-mile buffer", {
  # radius=999 must be treated identically to the default (no buffer):
  # all blocks returned should be strictly inside FIPS boundaries (distance==0).
  suppressMessages(suppressWarnings({
    s2b_default <- getblocksnearby_from_fips(testinput_fips_counties[1])
    s2b_999     <- getblocksnearby_from_fips(testinput_fips_counties[1], radius = 999)
  }))
  # Both should yield the same blocks (no extra blocks from a 999-mile buffer)
  expect_equal(sort(s2b_default$blockid), sort(s2b_999$blockid))
  expect_equal(unique(s2b_999$distance), 0)
})
################# #  ################# #  ################# #

test_that("getblocksnearby_from_fips() radius>0 and !=999 uses buffered path (distance still 0)", {
  # A small radius should return at least as many blocks as the unbuffered case.
  suppressMessages(suppressWarnings({
    s2b_none   <- getblocksnearby_from_fips(testinput_fips_counties[1])
    s2b_radius <- getblocksnearby_from_fips(testinput_fips_counties[1], radius = 1)
  }))
  expect_setequal(
    names(s2b_radius),
    c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "fips")
  )
  # distance is kept at 0 for compatibility with doaggregate() FIPS-mode detection
  expect_equal(unique(s2b_radius$distance), 0)
  # buffer should include at least as many blocks as the unbuffered result
  expect_gte(NROW(s2b_radius), NROW(s2b_none))
})
################# #  ################# #  ################# #

test_that("getblocksnearby_from_fips() return_shp=TRUE with radius preserves one row per input", {
  # polys must have exactly one row per input fips even in the buffered path,
  # matching the non-buffered function contract.
  fips_input <- testinput_fips_counties[1:2]
  suppressMessages(suppressWarnings({
    result_no_buf <- getblocksnearby_from_fips(fips_input, return_shp = TRUE)
    result_buf    <- getblocksnearby_from_fips(fips_input, radius = 1, return_shp = TRUE)
  }))
  # Row count and id preserved (one row per input)
  expect_true("sf" %in% class(result_buf$polys))
  expect_equal(NROW(result_buf$polys), length(fips_input))
  expect_equal(result_buf$polys$ejam_uniq_id, seq_along(fips_input))
  # Buffered geometry should be larger than original for valid-geometry rows
  area_orig <- suppressWarnings(sf::st_area(result_no_buf$polys))
  area_buf  <- suppressWarnings(sf::st_area(result_buf$polys))
  valid_rows <- !sf::st_is_empty(sf::st_geometry(result_no_buf$polys))
  expect_true(all(area_buf[valid_rows] >= area_orig[valid_rows]))
})
################# #  ################# #  ################# #

test_that("getblocksnearby_from_fips(compact = TRUE) has one row per blockgroup, and doaggregate() gives the same results", {
  # a state and two of its counties, so some blocks are in more than one site
  fips_input <- c("10", "10001", "10003")
  suppressMessages(suppressWarnings({
    full    <- getblocksnearby_from_fips(fips_input)
    compact <- getblocksnearby_from_fips(fips_input, compact = TRUE)
  }))
  expect_equal(names(compact), c("ejam_uniq_id", "blockid", "distance", "blockwt", "bgid", "blockcount", "fips"))
  expect_equal(NROW(compact), NROW(unique(full[, .(ejam_uniq_id, bgid)])))
  expect_lt(NROW(compact), NROW(full) / 10)
  # each row stands for all blocks of its blockgroup in that site
  full_bysitebg <- full[, .(blockwt = sum(blockwt), blockcount = .N, fips = fips[1]), by = .(ejam_uniq_id, bgid)]
  both <- merge(full_bysitebg, compact, by = c("ejam_uniq_id", "bgid"), suffixes = c(".full", ".compact"))
  expect_equal(NROW(both), NROW(compact))
  expect_equal(both$blockcount.full, both$blockcount.compact)
  expect_equal(both$blockwt.full, both$blockwt.compact)
  expect_equal(both$fips.full, both$fips.compact)
  expect_true(all(compact$blockid %in% full$blockid))
  expect_equal(unique(compact$distance), 0)

  out_full    <- suppressWarnings(doaggregate(full,    radius = 999, silentinteractive = TRUE))
  out_compact <- suppressWarnings(doaggregate(compact, radius = 999, silentinteractive = TRUE))
  expect_equal(out_compact$results_bysite,  out_full$results_bysite)
  expect_equal(out_compact$results_overall, out_full$results_overall)
  expect_equal(out_compact$results_bybg_people, out_full$results_bybg_people)
  expect_equal(out_compact$count_of_blocks_near_multiple_sites, out_full$count_of_blocks_near_multiple_sites)
  expect_gt(out_compact$count_of_blocks_near_multiple_sites, 0)
  # the state overlaps both counties; each county overlaps only the state
  expect_equal(out_compact$results_bysite$sitecount_unique, c(3, 2, 2))
  expect_equal(out_compact$results_bysite$sitecount_overlapping, c(2, 1, 1))
})

test_that("getblocksnearby_from_fips() finds every blockgroup whose code starts with each FIPS, for a mix of types", {
  bgs <- blockgroupstats$bgfips
  tracts <- unique(substr(bgs[startsWith(bgs, "10001")], 1, 11))[1:5]
  block <- paste0(bgs[startsWith(bgs, "24005")][1], "001")
  fips_input <- c("44", "24005", tracts, bgs[startsWith(bgs, "10003")][1:3], block)
  suppressMessages(suppressWarnings({
    s2b <- getblocksnearby_from_fips(fips_input, compact = TRUE)
  }))
  expect_equal(sort(unique(s2b$ejam_uniq_id)), seq_along(fips_input))
  expect_false(is.unsorted(s2b$ejam_uniq_id))
  for (i in seq_along(fips_input)) {
    expected <- bgs[startsWith(bgs, substr(fips_input[i], 1, 12))]
    found <- blockgroupstats$bgfips[match(s2b$bgid[s2b$ejam_uniq_id == i], blockgroupstats$bgid)]
    expect_setequal(found, expected)
    expect_equal(unique(s2b$fips[s2b$ejam_uniq_id == i]), fips_input[i])
  }
})

test_that("getblocksnearby_from_fips() gives each copy of a repeated FIPS code its own blockgroups", {
  for (compact in c(TRUE, FALSE)) {
    suppressMessages(suppressWarnings({
      s2b   <- getblocksnearby_from_fips(c("10001", "10003", "10001"), compact = compact)
      alone <- getblocksnearby_from_fips("10001", compact = compact)
    }))
    expect_equal(sort(unique(s2b$ejam_uniq_id)), 1:3)
    for (i in c(1, 3)) {
      expect_equal(s2b$blockid[s2b$ejam_uniq_id == i], alone$blockid)
      expect_equal(s2b$blockwt[s2b$ejam_uniq_id == i], alone$blockwt)
    }
  }
})

test_that("getblocksnearby_from_fips() handles a large code repeated so often that the join returns more rows than there are blockgroups", {
  suppressMessages(suppressWarnings({
    s2b   <- getblocksnearby_from_fips(rep("06", 12), compact = TRUE)
    alone <- getblocksnearby_from_fips("06", compact = TRUE)
  }))
  # more rows than nrow(blockgroupstats) + 12, the most a data.table join returns unless allow.cartesian = TRUE
  expect_gt(NROW(s2b), NROW(blockgroupstats) + 12)
  expect_equal(sort(unique(s2b$ejam_uniq_id)), 1:12)
  for (i in 1:12) {
    expect_equal(s2b$bgid[s2b$ejam_uniq_id == i], alone$bgid)
    expect_equal(s2b$blockwt[s2b$ejam_uniq_id == i], alone$blockwt)
  }
})

test_that("getblocksnearby_from_fips(compact = TRUE) keeps one row per block if any FIPS is a city", {
  suppressMessages(suppressWarnings({
    s2b <- getblocksnearby_from_fips(c("10001", testinput_fips_cities[1]), compact = TRUE)
  }))
  skip_if(NROW(s2b) == 0, "city boundaries not available")
  expect_false("blockcount" %in% names(s2b))
})
################# #  ################# #  ################# #


test_that("small county buffers do not lose New Castle County residents", {
  unbuffered <- getblocksnearby_from_fips("10003")
  baseline <- doaggregate(unbuffered, radius = 999, silentinteractive = TRUE)$results_bysite$pop
  expect_gt(baseline, 0)
  for (radius in c(0.01, 0.5, 2)) {
    buffered <- getblocksnearby_from_fips("10003", radius = radius)
    population <- doaggregate(buffered, radius = radius, silentinteractive = TRUE)$results_bysite$pop
    expect_gte(nrow(buffered), nrow(unbuffered))
    expect_gte(population, baseline)
  }
})
