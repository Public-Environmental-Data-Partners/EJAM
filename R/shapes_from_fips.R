
############################################################################# #
#  shapes_from_fips  ####
############################################################################# #


#' Download shapefiles based on FIPS codes of States, Counties, Cities/CDPs, Tracts, or Blockgroups (not blocks)
#'
#' @param fips vector of one or more Census FIPS codes such as from [name2fips()]
#'
#' @param myservice_blockgroup A feature-service URL (the existing default),
#'   "cartographic", or "tiger". The latter two use optional package tigris to
#'   download and cache one boundary file per state, without requesting ACS data.
#'   This can be much faster than repeated service queries for many blockgroups.
#'   "cartographic" uses smaller, generalized 1:500,000 boundaries: fast to
#'   download and draw, but simplified and clipped along shorelines. Use it for
#'   overview maps, not precise area, buffering, or point-in-polygon analysis.
#'   "tiger" retains full TIGER/Line boundary detail; files are larger and slower
#'   to download and draw, but state-file caching still avoids repeated queries.
#'   The default service follows the active ACS vintage (Esri for 2022/2023,
#'   Census TIGERweb ACS2024 for 2024);
#'   tigris is required only when explicitly selecting either tigris option.
#' @param myservice_tract URL of feature service to get tract shapes from.
#'   The "cartographic" and "tiger" options are not implemented for tracts;
#'   the tract helper warns and uses its default service if these are requested.
#' @param myservice_place only "tiger" is implemented
#' @param myservice_county URL of feature service to get shapes from,
#'   or "cartographic" or "tiger" to use approx or slow/accurate bounds from tidycensus and tigris packages.
#'   Note State bounds are built into this package as data so do not need to be downloaded from a service.
#'   County bounds are too, as of the [counties_shapefile] dataset: the default
#'   "cartographic" County bounds are served from that built-in dataset rather than
#'   downloaded, falling back to downloading only for any FIPS not found there.
#' @param allow_multiple_fips_types if enabled, set TRUE to allow mix of blockgroup, tract, city, county, state fips
#' @param year Boundary year for [tigris::places()] and for blockgroups when
#'   selecting "cartographic" or "tiger". NULL (the default) uses the
#'   calendar-predicted latest TIGER/Line places vintage for places (assuming
#'   an October 14 annual release, without checking publication),
#'   and [acs_endyear()] for those blockgroups. Places define areas to analyze
#'   and need not share the vintage of the demographic data overlaid on them.
#'   Specify a year explicitly to use another vintage for these downloads.
#'   County downloads continue to use [acs_endyear()]; built-in county/state
#'   boundaries must be rebuilt for the release's demographic geography.
#'   Default tract/blockgroup services follow the active ACS vintage.
#'   Service URLs determine their own vintage;
#'   year does not change the vintage embedded in a URL.
#'   Requested places without a boundary warn with their FIPS codes and year;
#'   their rows retain empty geometry, without substituting another vintage.
#' @details
#'  Results follow the input FIPS order, including duplicates. Empty geometry
#'  rows preserve positional alignment for invalid inputs and for valid FIPS
#'  whose polygons could not be obtained. Only the supported FIPS types are
#'  downloaded; validation and Shiny errors retain their existing behavior.
#'
#' Choose the boundary source explicitly when accuracy matters. A speed gain
#' from state-file caching does not require simplifying the boundaries: use
#' "tiger" to retain detail. Simplification with "cartographic" can change area,
#' point membership, and buffer results, even if the FIPS codes are unchanged.
#' Cached tigris blockgroups can be read offline; other download paths retain
#' their connectivity checks. Missing polygons remain empty rows in the output.
#'
#'  Blocks are not implemented yet here. For info on blocks bounds, see  [tigris::block_groups()]
#'  Also note the [blockwts] dataset had a placeholder column block_radius_miles that
#'  was just zero values, but see notes in EJAM/data-raw/datacreate_blockwts.R on how it could be obtained.
#'  If it were used, it could be a way to quickly get the area of each block,
#'  using the formula  area = pi * (block_radius_miles^2)
#'
#'  For zip code boundaries, see [shapes_from_zip()] and [EJAM documentation](`r paste0(EJAM::url_package("docs"), "/articles/zipcodes.html")`) article on zipcodes.
#'
#' @return spatial data.frame with one row per fips (assuming any fips are valid)
#' @examples
#'  # shp2 = shapes_from_fips("10001", "10005") # Counties not zip codes!
#'
#'  fipslist = list(
#'   statefips = name2fips(c('DE', 'RI')),
#'   countyfips = fips_counties_from_state_abbrev(c('DE')),
#'   cityfips = name2fips(c('chelsea,MA', 'st. john the baptist parish, LA')),
#'   tractfips = substr(blockgroupstats$bgfips[300:301], 1, 12),
#'   bgfips = blockgroupstats$bgfips[300:301]
#'   )
#'   shp <- list()
#'   \donttest{
#'    for (i in seq_along(fipslist)) {
#'     shp[[i]] <- shapes_from_fips(fipslist[[i]])
#'     print(shp[[i]])
#'     # mapfast(shp[[i]])
#'    }
#'   }
#'
#'
#' @export
#'
shapes_from_fips <- function(fips,
                             myservice_blockgroup = shapes_acs_boundary_service("blockgroup"),
                             myservice_tract = shapes_acs_boundary_service("tract"),
                             myservice_place  = 'tiger',
                             myservice_county = 'cartographic',
                             #  myservice_county = paste0("https://services.arcgis.com/P3ePLMYs2RVChkJx/",
                             # "ArcGIS/rest/services/USA_Boundaries_2022/FeatureServer/2/query"), # an alternative
                             # myservice_state is built into the package as dataset
                             allow_multiple_fips_types = TRUE,
                             year = NULL
) {

  # preserve original input SORT order ####
  fips <- fips_lead_zero(fips) # or else merge with this will fail later
  original_order <- data.frame(n = seq_along(fips), fips = fips)

  ########################## #
  # validation of input fips types ####

  oktypes <- c("blockgroup", "tract", "city", "county", "state") # NOT block - but maybe we should return at least lat,lon of blocks?

  # in shapes_from_fips() try to either get block bounds via API or substitute a point/circle using blockpoints lat,lon info for block fips ***
  # or else ensure other functions like map_ejam_plus_shp() can handle an empty geometry row better

  suppressWarnings({
    ftype <- fipstype(fips) # NULL or NA or one of oktypes or "block"
  })
  if (is.null(ftype)) {  # this happens if fips is null or length 0 or not vector, e.g.
    if (shiny::isRunning()) {
      shiny::validate("Cannot obtain boundaries of Census units because no fips provided.")
      return(NULL)
    } else {
      warning("Cannot obtain boundaries of Census units because no fips provided.")
      return(NULL)
    }
  }
  ## now confirm they are valid fips -- fipstype() initially just checked if nchar is plausible
  #
  ftype[!fips_valid(fips)] <- NA # say the type is NA now, so "99" which fipstype() reported as ftype <- "state" is now just ftype <- NA

  if (!any( ftype[!is.na(ftype)] %in% oktypes)) {
    if (shiny::isRunning()) {
      shiny::validate("Cannot obtain boundaries of Census units because no valid fips provided or no fips of a valid type.")
      return(NULL) # I think shiny app needs NULL, not empty table
    } else {
      warning("Cannot obtain boundaries of Census units because no valid fips provided or no fips of a valid type.")
      return(shapes_empty_table(fips)) # return one row per fips even though they are all invalid
    }
  }
  if (any(!(ftype[!is.na(ftype)] %in% oktypes))) { # probably only possible if some appear to be blocks
    # if (any(ftype[!is.na(ftype)] %in% 'block')) {
    if (shiny::isRunning()) {
      shiny::validate("Cannot obtain boundaries of some Census units because they are not a supported type.")
      shp_combined <- NULL # but valid types will get appended
    } else {
      warning("Cannot obtain boundaries of some Census units because they are not a supported type.")
      shp_combined <- NULL # but valid types will get appended
    }
  }
  if (allow_multiple_fips_types && length(unique(ftype)) > 1) {
    shp_combined <- NULL
  } else {
    shp_combined <- NULL
    allow_multiple_fips_types <- FALSE
  }
  ########################## #

  if (!allow_multiple_fips_types && length(intersect(ftype, oktypes)) > 1) {
    if (shiny::isRunning()) {
      shiny::validate("This dataset contains more than one type of FIPS code. Analysis can only be run on datasets with one type of FIPS codes.")
      shp_combined <- NULL
    } else {
      stop("This dataset contains more than one type of FIPS code. Analysis can only be run on datasets with one type of FIPS codes.")
    }
  }

  # State bounds and the default county bounds can be served without a network.
  # Check only after validating the FIPS, and before the try() download handlers,
  # so an offline download request retains its clear error rather than empty shapes.
  tigris_blockgroups <- isTRUE(myservice_blockgroup[1] %in% c("cartographic", "tiger"))
  if (tigris_blockgroups && any(ftype %in% "blockgroup") &&
      !requireNamespace("tigris", quietly = TRUE)) {
    stop("Install tigris for cartographic or tiger blockgroups, or use a service URL", call. = FALSE)
  }
  # Let tigris try its cache before requiring a network connection.
  needs_download <- any(ftype %in% c("tract", "city")) ||
    (any(ftype %in% "blockgroup") && !tigris_blockgroups)
  county_fips <- fips[ftype %in% "county"]
  if (length(county_fips) > 0) {
    needs_download <- needs_download ||
      !isTRUE(myservice_county[1] %in% "cartographic") ||
      is.null(shapes_counties_from_countyfips_local(county_fips))
  }
  if (needs_download && offline_cat()) {
    stop("Cannot download boundaries - No internet connection seems to be available.")
  }

  previous_options <- options(tigris_use_cache = TRUE)
  on.exit(options(previous_options), add = TRUE)
  # options(tigris_year = 2022) # uses default of the tigris package version installed

  error_downloading <- function(shp) {
    if (inherits(shp, "try-error")) {
      if (shiny::isRunning()) {
        shiny::validate("unable to obtain Census unit boundaries to map the requested fips codes")
        return(NULL)
      } else {
        # stop("Error in downloading shapefile from API. Check your internet connection and the API URL.")
        # The message is the same as it has been. The class and the download_error field let a caller
        # tell a failed download apart from boundaries that do not exist, and see why it failed.
        warning(warningCondition(
          "Error in downloading some shapefile data from API. Check your internet connection and the API URL.",
          download_error = trimws(conditionMessage(attr(shp, "condition"))),
          class = "ejam_boundary_download_failed",
          call = sys.call()
        ))
        return(TRUE)
      }
    } else {
      return(FALSE)
    }
  }
  ########################### #
  ##                                                  blockgroup ####
  expectedtype <- 'blockgroup'
  if (allow_multiple_fips_types) {
    oktype <- ftype %in% expectedtype & !is.na(ftype)
    if (any(oktype)) {
      x <- try(shapes_blockgroups_from_bgfips(fips[oktype], myservice = myservice_blockgroup, year = year), silent = TRUE)
      errx <- error_downloading(x)
      if (is.null(errx)) {return(NULL)} # NULL means it is in a shiny app, which expects this to abort and return NULL if there is any problem
      if (errx) {shp_this <- shapes_empty_table(fips[oktype])} else {shp_this <- x} # if errx, provide NA rows of empty polygon
      shp_combined <- data.table::rbindlist(list(shp_combined, shp_this), fill = TRUE,
                                            ignore.attr = TRUE) # combines with any other types found so far, even if colnames and class (MULTIPOLYGON vs POLYGON) differ
    }
  } else {
    if (all(ftype[!is.na(ftype)] %in% 'blockgroup')) {
      shp_combined <- try(shapes_blockgroups_from_bgfips(fips, myservice = myservice_blockgroup, year = year), silent = TRUE)
    }
  }
  ##                                                  tract ####
  expectedtype <- 'tract'
  if (allow_multiple_fips_types) {
    oktype <- ftype %in% expectedtype & !is.na(ftype)
    if (any(oktype)) {
      x <- try(shapes_tract_from_tractfips(fips[oktype], myservice = myservice_tract), silent = TRUE)
      errx <- error_downloading(x)
      if (is.null(errx)) {return(NULL)} # NULL means it is in a shiny app, which expects this to abort and return NULL if there is any problem
      if (errx) {shp_this <- shapes_empty_table(fips[oktype])} else {shp_this <- x} # if errx, provide NA rows of empty polygon
      shp_combined <- data.table::rbindlist(list(shp_combined, shp_this), fill = TRUE,
                                            ignore.attr = TRUE) # combines with any other types found so far, even if colnames and class (MULTIPOLYGON vs POLYGON) differ
    }
  } else {
    if (all(ftype[!is.na(ftype)] %in% 'tract')) {
      shp_combined <- try(shapes_tract_from_tractfips(fips, myservice = myservice_tract), silent = TRUE)
    }
  }
  ##                                                  city ####
  expectedtype <- 'city'
  if (allow_multiple_fips_types) {
    oktype <- ftype %in% expectedtype & !is.na(ftype)
    if (any(oktype)) {
      x <- try(shapes_places_from_placefips(fips[oktype], myservice = myservice_place, year = year), silent = TRUE)
      errx <- error_downloading(x)
      if (is.null(errx)) {return(NULL)} # NULL means it is in a shiny app, which expects this to abort and return NULL if there is any problem
      if (errx) {shp_this <- shapes_empty_table(fips[oktype])} else {shp_this <- x} # if errx, provide NA rows of empty polygon
      shp_combined <- data.table::rbindlist(list(shp_combined, shp_this), fill = TRUE,
                                            ignore.attr = TRUE) # combines with any other types found so far, even if colnames and class (MULTIPOLYGON vs POLYGON) differ
    }
  } else {
    if (all(ftype[!is.na(ftype)] %in% 'city')) {
      shp_combined <- try(shapes_places_from_placefips(fips, myservice = myservice_place, year = year), silent = TRUE)
    }
  }
  ##                                                  county ####
  expectedtype <- 'county'
  if (allow_multiple_fips_types) {
    oktype <- ftype %in% expectedtype & !is.na(ftype)
    if (any(oktype)) {
      x <- try(shapes_counties_from_countyfips(fips[oktype], myservice = myservice_county), silent = TRUE)
      errx <- error_downloading(x)
      if (is.null(errx)) {return(NULL)} # NULL means it is in a shiny app, which expects this to abort and return NULL if there is any problem
      if (errx) {shp_this <- shapes_empty_table(fips[oktype])} else {shp_this <- x} # if errx, provide NA rows of empty polygon
      shp_combined <- data.table::rbindlist(list(shp_combined, shp_this), fill = TRUE,
                                            ignore.attr = TRUE) # combines with any other types found so far, even if colnames and class (MULTIPOLYGON vs POLYGON) differ
    }
  } else {
    if (all(ftype[!is.na(ftype)] %in% 'county')) {
      shp_combined <- try(shapes_counties_from_countyfips(fips[ftype %in% "county"], myservice = myservice_county), silent = TRUE)
    }
  }
  ##                                                  state ####
  expectedtype <- 'state'
  if (allow_multiple_fips_types) {
    oktype <- ftype %in% expectedtype & !is.na(ftype)
    if (any(oktype)) {
      x <- try(shapes_state_from_statefips(fips[oktype]),  silent = TRUE)
      errx <- error_downloading(x)
      if (is.null(errx)) {return(NULL)} # NULL means it is in a shiny app, which expects this to abort and return NULL if there is any problem
      if (errx) {shp_this <- shapes_empty_table(fips[oktype])} else {shp_this <- x} # if errx, provide NA rows of empty polygon
      shp_combined <- data.table::rbindlist(list(shp_combined, shp_this), fill = TRUE,
                                            ignore.attr = TRUE) # combines with any other types found so far, even if colnames and class (MULTIPOLYGON vs POLYGON) differ
    }
  } else {
    if (all(ftype[!is.na(ftype)] %in% 'state')) {
      shp_combined <- try(shapes_state_from_statefips(fips), silent = TRUE)
    }
  }

  ####################### #
  if (!allow_multiple_fips_types) {
    if (length(intersect(ftype, oktypes)) == 0) {
      if (shiny::isRunning()) {
        shiny::validate(paste0("This dataset contains no FIPS codes that are an allowed type. Analysis can only be run on datasets with these types of FIPS codes:",
                               paste0(oktypes, collapse = ",")))
        shp_combined <- NULL
      } else {
        # maybe return an empty table
        warning(paste0("This dataset contains no FIPS codes that are an allowed type. Analysis can only be run on datasets with these types of FIPS codes:",
                       paste0(oktypes, collapse = ",")))
        shp_combined <- shapes_empty_table(fips)
      }
    }
    if (length(intersect(ftype, oktypes)) == 1) {
      errshp <- error_downloading(shp_combined)
      if (is.null(errshp)) {return(NULL)} # NULL means it is in a shiny app, which expects this to abort and return NULL if there is any problem
      if (errshp) {shp_combined <- shapes_empty_table(fips)} else { } # else shp_combined is ok
    }
  }
  ####################### #

  # convert it back into an sf object, since it has been made a non-sf data.table via rbindlist() above
  shp_combined <- sf::st_as_sf(data.table::setDF(shp_combined))
  shp_combined$geometry <- sf::st_cast(shp_combined$geometry) # since some were POLYGON and some MULTIPOLYGON
  ####################### #

  ## restore original input SORT order ####
  ##   original_order <- data.frame(n = seq_along(fips), fips = fips)
  #
  #  note this handles NA fips, duplicated fips in inputs, and fips missing from shp_combined:
  z <- merge(shp_combined, original_order, by.x = "FIPS", by.y = "fips", all.y = TRUE, all.x = FALSE)
  z <- unique(z)
  z <- z[order(z$n), ]
  rownames(z) <- NULL
  return(z)

  # warn if output shp_combined$FIPS do not match input original_order$fips??

  # shp_combined <- shp_combined[1:NROW(shp_combined), ] # see note below
  #
  # NOTE: # somehow that 1:NROW() seemed to help avoid an error msg:
  # x = c(testinput_fips_blockgroups[1:2], testinput_fips_cities)
  # x = shapes_from_fips(x)
  # #sf::st_area(x) # ERROR MSG: Error in CPL_write_wkb(x, EWKB) : Not compatible with requested type: [type=list; target=double].
  # x = x[1:NROW(x), ]
  # sf::st_area(x) # NO ERROR MSG.
}
# .------------------------------------ ####
########################### # ########################### # ########################### # ########################### #

#                                                   states ####

#' Get boundaries of State(s) for mapping
#'
#' @param fips vector of one or more State FIPS codes
#' @seealso [shapes_from_fips()]
#' @return spatial data.frame of boundaries
#'
#' @keywords internal
#'
shapes_state_from_statefips <- function(fips) {

  expectedtype = 'state'

  ftype = fipstype(fips)
  if (all(is.na(ftype))) {
    warning('no valid fips')
    return(NULL)
  }
  if (!all(ftype[!is.na(ftype)] %in% expectedtype)) {
    stop("expected all valid fips to be for", expectedtype)
  }
  fips = fips_lead_zero(fips)
  fips = fips[fips_valid(fips)]
  if (length(fips) == 0) {stop('no valid fips')}

  ## ensure original rows ####
  # original sort order, and ensure NROW(shp) output is same as length(fips) input
  # retain only 1 row per input fips (even if invalid FIPS or valid FIPS lacking downloaded boundaries)
  # sf must be loaded before subsetting, or `[` falls back to the data.frame method -- see below
  requireNamespace("sf", quietly = TRUE)
  shp <- states_shapefile[match(fips, states_shapefile$GEOID), ]
  shp$FIPS <- shp$GEOID

  shp <- shapefile_dropcols(shp)
  shp <- shapefile_addcols(shp)
  shp <- shapefile_sortcols(shp)
  return(shp)
}
########################### # ########################### # ########################### # ########################### #

#                                                  counties ####

# utility to turn "Kent County, Delaware" into "Kent County"
# (used by both the built-in-boundaries path and the download path, so that
#  the NAME column is identical no matter where the boundaries came from)

drop_comma_statename <- function(countyname_state) {gsub(", .*$", "", countyname_state)}

#' Get County boundaries from the [counties_shapefile] dataset built into this package
#'
#' @details Mirrors what [shapes_state_from_statefips()] does for States.
#'
#'   [counties_shapefile] holds the Census Bureau cartographic boundary file, which
#'   is the same source and resolution the `myservice = 'cartographic'` download
#'   path returns (tidycensus/tigris with `cb = TRUE`), so using it avoids a
#'   network round-trip without changing which boundaries are used.
#'
#'   This returns NULL rather than partial results if any requested FIPS is not
#'   in the built-in dataset, so that the caller can fall back to downloading
#'   and no request is ever silently served with some counties missing.
#'
#' @param fips vector of County FIPS codes, already zero-padded and validated
#' @seealso [shapes_from_fips()] [shapes_counties_from_countyfips()] [counties_shapefile]
#' @return spatial data.frame of boundaries, shaped like the download path's output,
#'   or NULL if the built-in dataset cannot serve every requested FIPS
#'
#' @keywords internal
#'
shapes_counties_from_countyfips_local <- function(fips) {

  # sf is in Imports but NAMESPACE imports nothing from it, so an installed EJAM
  # does not load sf until the first sf:: call. Until then sf's `[` methods are
  # not registered, and subsetting this sf dataset falls back to the data.frame
  # method, which turns the geometry column into a plain list and drops
  # sf_column -- the pkgdown failure in the counties vignette. load_all() hides
  # this because it loads every Imports package.
  if (!requireNamespace("sf", quietly = TRUE)) {return(NULL)}
  cshp <- tryCatch(counties_shapefile, error = function(e) NULL)
  if (is.null(cshp) || !all(c("GEOID", "geometry") %in% names(cshp))) {
    return(NULL)
  }

  # Never serve stale bundled counties after the demographic vintage changes.
  if (!identical(release_geography_boundary_year(cshp), release_geography_year())) return(NULL)

  idx <- match(fips, cshp$GEOID)
  if (anyNA(idx)) {
    # at least one requested county is not among the built-in boundaries
    # (e.g., a newly created or renumbered county fips), so let the caller
    # download all of them instead of returning a partly-empty answer
    return(NULL)
  }

  shp <- shapefile_fix_sf_column(cshp[idx, ]) # the `$<-` below reads sf_column too
  shp$FIPS <- fips # keep the original input fips, as the download path does
  # build NAME exactly as the download path does, so output does not depend on source
  shp$NAME <- drop_comma_statename(fips2countyname(shp$FIPS))
  shp <- shapefile_fix_sf_column(shp[ , c('NAME', 'FIPS', 'geometry')])

  shp <- shapefile_dropcols(shp)
  shp <- shapefile_addcols(shp)
  shp <- shapefile_sortcols(shp)
  rownames(shp) <- NULL
  return(shp)
}
########################### # ########################### # ########################### # ########################### #

#' Get Counties boundaries via API, to map them
#'
#' @details Used [sf::read_sf()], which is an alias for [sf::st_read()]
#'   but with some modified default arguments.
#'   read_sf is quiet by default/ does not print info about data source, and
#'   read_sf returns an sf-tibble rather than an sf-data.frame
#'
#'   But note the tidycensus and tigris R packages can more quickly get county boundaries for mapping.
#'
#' @seealso [shapes_from_fips()]
#' @param countyfips FIPS codes as 5-character strings (or numbers) in a vector
#'   as from fips_counties_from_state_abbrev("DE")
#' @param outFields can be "*" for all, or can be
#'   just some variables like SQMI, POPULATION_2020, etc., or none
#' @param myservice URL of feature service to get shapes from
#'   or "cartographic" or "tiger" to use approx or slow/accurate bounds from tidycensus and tigris packages.
#'   Note that "cartographic" (the default) is normally served from the
#'   [counties_shapefile] dataset built into this package, without downloading - see `use_local`.
#' @param use_local if TRUE (the default) and `myservice` is "cartographic",
#'   County boundaries come from the [counties_shapefile] dataset built into this
#'   package instead of being downloaded, which avoids a network round-trip
#'   (and avoids needing a CENSUS_API_KEY) for every County map or report.
#'   Downloading is still used as a fallback for any FIPS not found in that dataset.
#'   Set FALSE to force downloading. Ignored when `myservice` is "tiger" or a
#'   feature-service URL, since those request different boundaries.
#'
#' @return spatial object via [sf::st_read()]
#'
#' @keywords internal
#'
shapes_counties_from_countyfips <- function(countyfips = '10001', outFields = c("NAME", "FIPS", "STATE_ABBR", "STATE_NAME"), # "",
                                            myservice = c(
                                              shapes_acs_boundary_service("county"),
                                              paste0("https://services.arcgis.com/P3ePLMYs2RVChkJx/ArcGIS/rest/services/",
                                                     "USA_Counties_and_States_with_PR/FeatureServer/0/query"),
                                              'cartographic', 'tiger'
                                            )[3],
                                            use_local = TRUE
) {

  acs_endyear_carto_tiger = acs_endyear()

  # for a vector of  FIPS,
  # was using looped/batched arcgis API to obtain map boundaries of just those census units
  # but faster to use tigris and tidycensus packages

  fips = countyfips

  expectedtype = 'county'

  ftype = fipstype(fips)
  if (all(is.na(ftype))) {
    warning('no valid fips')
    return(NULL)
  }

  if (!all(ftype[!is.na(ftype)] %in% expectedtype)) {
    stop("expected all valid fips to be for", expectedtype)
  }
  fips = fips_lead_zero(fips)
  fips = fips[fips_valid(fips)]
  if (length(fips) == 0) {stop('no valid fips')}

  ## > built-in boundaries (no download) ####
  # The default 'cartographic' bounds are built into the package as counties_shapefile,
  # mirroring how State bounds come from states_shapefile. This is checked before the
  # CENSUS_API_KEY check below on purpose: serving locally needs no key and no network.
  # shapes_counties_from_countyfips_local() returns NULL unless it can serve every
  # requested fips, in which case we fall through to downloading as before.
  # isTRUE() around the %in% keeps this safe if myservice is NULL or NA
  if (isTRUE(use_local) && isTRUE(myservice[1] %in% "cartographic")) {
    shp_local <- shapes_counties_from_countyfips_local(fips)
    if (!is.null(shp_local)) {
      return(shp_local)
    }
  }

  tidycensus_ok <- TRUE
  # >>> check if census api key available *** ####
  if (nchar(Sys.getenv("CENSUS_API_KEY")) == 0) {
    tidycensus_ok <- FALSE
    warning("envt var CENSUS_API_KEY not found - tidycensus (>= 1.8) now requires a Census API key and tidycensus::get_acs() will error without one. Set it with tidycensus::census_api_key(\"YOUR KEY\", install = TRUE) - see ?tidycensus::census_api_key  ")
  }
  if (myservice[1] %in% c("cartographic", "tiger") && tidycensus_ok) {
    ## > tidycensus ok ####

    # use tidycensus pkg
    # library(tidycensus)
    # library(tidyverse)

    if (myservice[1] == 'cartographic') {usecb = TRUE}
    if (myservice[1] == 'tiger') {usecb = FALSE}

    options(tigris_use_cache = TRUE) # done in .onAttach() now

    # get_acs() can get all counties for a list of states, or selected counties from 1 state,
    #  but is not able to get just selected counties from more than 1 state in a single function call,
    #  probably since the parameters expect a vector of 3-digit county fips that do not include 2 state digits (or county names without )
    # so we have to
    # a) loop over States here, get just selected counties from 1 state at a time (no)
    # or
    # b) do 1 call to get ALL counties in specified states and then drop unrequested counties (yes)
    #
    # Get ALL counties in each relevant state, then drop unrequested ones

    mystates <- unique(fips2state_fips(fips))
    if ('72' %in% mystates) {warning("cannot map PR")}
    mystates <- setdiff(mystates, "72")

    ## e.g., testing
    # x[ x$label %in% "Estimate!!Total:" & x$geography  %in% "block group",]
    # shp <- get_acs(
    #   geography = "county",
    #   variables = "B01001_001", # B01001_001 is the correct total population estimate.
    #   state = c("44", "10"),
    #   geometry = TRUE,
    #   year = 2022,
    #   show_call = TRUE
    # )

    shp <- tidycensus::get_acs(
      geography = "county",
      variables = "B01001_001", # we do not actually need it here since blockgroupstats has it
      cb = usecb, ## TRUE MEANS FASTER DOWNLOAD BUT LESS ACCURATE
      state = mystates,
      # county =  substr(unique(fips), 3,5), # this function expects county fips to be only the county portion without the 2 state digits
      geometry = TRUE,
      year = as.numeric(acs_endyear_carto_tiger),
      survey = 'acs5',
      # key = , # API key would go here, e.g. Sys.getenv("CENSUS_API_KEY")
      show_call = TRUE
    )

    # now drop unrequested counties
    shp <- shp[shp$GEOID %in% fips, ] # GEOID is the 5-digit county fips here
    names(shp) <- gsub("GEOID", "FIPS", names(shp))
    shp$NAME <-  drop_comma_statename(fips2countyname(shp$FIPS)) # also done later by fips2name() but ok to leave it like this

    ## STATE_ABBR, STATE_NAME, sqmi, POP_SQMI, pop, etc. all now added by shapefile_addcols()
    ##
    ##  can get these pop variables later:
    ##  now leaving out these 2 columns since pop is just like blockgroupstats data and MOE for county is trivial/NA
    ##  popvarname, 'pop_moe',
    ##  popvarname likely but not necessarily the same as pop from fips2pop() which is ACS 5yr from blockgroupstats
    ##  and pop gets added by shapefile_addcols() now via fips2pop()
    #
    # popvarname = paste0("pop_est_acs5_", substr(acs_endyear_carto_tiger, 3, 4))
    # popvarname = "pop_est" # simpler
    # names(shp) <- gsub("estimate", popvarname, names(shp))
    # cat("Population estimate", popvarname, "is from B01001_001 in American Community Survey 5yr survey ending", acs_endyear_carto_tiger, " \n")
    # names(shp) <- gsub("moe", "pop_moe", names(shp))

    shp <- shapefile_fix_sf_column(shp)
    shp <- shapefile_fix_sf_column(shp[ , c('NAME', 'FIPS', 'geometry')])

    # fips was input, shp$FIPS is output column but need to make the sort order like input order
    if (any(sort(shp$FIPS) != sort(fips))) {warning("fips codes found in shapefile of boundaries are not all the same as fips requested")}
    ## ensure original rows ####
    # original sort order, and ensure NROW(shp) output is same as length(fips) input
    # retain only 1 row per input fips (even if invalid FIPS or valid FIPS lacking downloaded boundaries)
    shp <- shp[match(fips, shp$FIPS), ]
    shp$FIPS <- fips # now include the original fips in output even for rows that came back NA / empty polygon

    shp <- shapefile_dropcols(shp)
    shp <- shapefile_addcols(shp)
    shp <- shapefile_sortcols(shp)
    return(shp)

    ################## # ################## # ################## #

    ## NOTES ON NEWER FASTER WAY TO GET COUNTY BOUNDS FOR MAPPING

    ## EJAM:::shapes_counties_from_countyfips
    ## using the API at services.arcgis.com in a loop of 50 counties at a time
    ## was far too slow if you need >50 counties like all US counties.
    ##   e.g.,Might be 5-10 minutes for whole USA???
    ##   API in loop using batches of 50 took 30 seconds to download just 110 counties, as for system.time({shp = EJAM:::shapes_counties_from_countyfips(cfips) })
    ## so now using tidycensus pkg which relies on tigris pkg
    ## which takes about 4 seconds to get all US counties as approximate boundaries.
    ## and maybe 10-30 seconds to get more accurate TIGER/Line shapefiles the first time before cached.
    # https://walker-data.com/tidycensus/articles/spatial-data.html
    # geometry list-column describing the geometry of each feature, using the geographic coordinate system NAD 1983 (EPSG: 4269) which is the default for Census shapefiles.
    ## tidycensus uses the Census cartographic boundary shapefiles for faster processing;
    ## if you prefer the TIGER/Line shapefiles, set cb = FALSE in the function call.

    ################## #
    #            ## using tidycensus pkg
    # library(tidycensus)
    # library(tidyverse)
    # mystates = stateinfo$ST # 50+DC+PR
    # ## checked speeds:
    ## About 1-4 seconds for all counties faster cartographic bounds
    # system.time({
    #   mystates = stateinfo$ST
    #   shp <- get_acs(
    #     cb = TRUE, ## FASTER DOWNLOAD BUT LESS ACCURATE
    #     state = mystates,
    #     #    county =  substr(fips_counties_from_state_abbrev(mystates), 3,5),
    #     geography = "county",
    #     variables = "B01001_001",
    #     geometry = TRUE,
    #     year = 2022
    #   )
    # })
    #
    # ## About 14-25 seconds to DOWNLOAD more accurate TIGER/Line shapefiles the 1st time
    # ## (but once cached, just 3 seconds or sometimes up to 7 seconds)
    # system.time({
    #   mystates = stateinfo$ST
    #   shp_tiger <- get_acs(
    #     cb = FALSE, # more accurate but slower download
    #     state = mystates,
    #     #    county =  substr(fips_counties_from_state_abbrev(mystates), 3,5),
    #     geography = "county",
    #     variables = "B01001_001",
    #     geometry = TRUE,
    #     year = 2022
    #   )
    # })
    ################## # ################## # ################## #

  } else {
    # else:
    ## > tidycensus NOT ok ####
    if (myservice[1] %in% c("cartographic", "tiger") && !tidycensus_ok) {
      # those were requested but failed due to problem with census api key or tidycensus package
      warning(paste0("need tidycensus package and census API key to use myservice = '", myservice[1], "', so using default service instead"))
      myservice <- shapes_acs_boundary_service("county")
    }

    if (length(outFields) > 1) {
      outFields <- paste0(outFields, collapse = ",")
    }
    # outFields values:
    # from   https://services.arcgis.com/P3ePLMYs2RVChkJx/ArcGIS/rest/services/USA_Boundaries_2022/FeatureServer/2
    # OBJECTID (type: esriFieldTypeOID, alias: OBJECTID, SQL Type: sqlTypeOther, length: 0, nullable: false, editable: false)
    # NAME (type: esriFieldTypeString, alias: County Name, SQL Type: sqlTypeOther, length: 50, nullable: true, editable: true)
    # STATE_NAME (type: esriFieldTypeString, alias: State Name, SQL Type: sqlTypeOther, length: 20, nullable: true, editable: true)
    # STATE_ABBR (type: esriFieldTypeString, alias: State Abbreviation, SQL Type: sqlTypeOther, length: 2, nullable: true, editable: true)
    # STATE_FIPS (type: esriFieldTypeString, alias: State FIPS, SQL Type: sqlTypeOther, length: 2, nullable: true, editable: true)
    # COUNTY_FIPS (type: esriFieldTypeString, alias: County FIPS, SQL Type: sqlTypeOther, length: 3, nullable: true, editable: true)
    # FIPS (type: esriFieldTypeString, alias: FIPS Code, SQL Type: sqlTypeOther, length: 5, nullable: true, editable: true)
    # POPULATION (type: esriFieldTypeInteger, alias: 2022 Total Population, SQL Type: sqlTypeOther, nullable: true, editable: true)
    # POP_SQMI (type: esriFieldTypeDouble, alias: 2022 Population per square mile, SQL Type: sqlTypeOther, nullable: true, editable: true)
    # SQMI (type: esriFieldTypeDouble, alias: Area in square miles, SQL Type: sqlTypeOther, nullable: true, editable: true)
    # POPULATION_2020 (type: esriFieldTypeInteger, alias: 2020 Total Population, SQL Type: sqlTypeOther, nullable: true, editable: true)
    # POP20_SQMI (type: esriFieldTypeDouble, alias: 2020 Population per square mile, SQL Type: sqlTypeOther, nullable: true, editable: true)
    # Shape__Area (type: esriFieldTypeDouble, alias: Shape__Area, SQL Type: sqlTypeDouble, nullable: true, editable: false)
    # Shape__Length (type: esriFieldTypeDouble, alias: Shape__Length, SQL Type: sqlTypeDouble, nullable: true, editable: false)

    if (length(fips) > 50) {
      ## (loop if over 50 fips) ####
      # The API does let you get >50 at once but instead of figuring out that syntax, this function works well enough
      batchsize <- 50
      batches <- 1 + (length(fips) %/% batchsize)
      # ***  add code here to handle 50 at a time and assemble them
      out <- list()
      for (i in 1:batches) {
        first <- 1 + ((i - 1) * batchsize)
        last <- min(first + batchsize - 1, length(fips))

        out[[i]] <- shapes_counties_from_countyfips(fips[first:last], outFields = outFields, myservice = myservice)

      }
      out <- do.call(rbind, out)
      return(out)
    }

    # > ejscreen service ####
    if (grepl("ejscreen", myservice, ignore.case = TRUE)) {FIPSVARNAME <- "ID"} else {FIPSVARNAME <- "FIPS"}
    if (shapes_is_census_service(myservice)) {
      FIPSVARNAME <- "GEOID"
      outFields <- "*" # Census schema is normalized below by shapefile_addcols().
    }
    myurl <- httr2::url_parse(myservice)
    myurl$query <- list(
      where = paste0(paste0(FIPSVARNAME, "='", fips, "'"), collapse = " OR "),  ########################### #
      outFields = outFields,
      returnGeometry = "true",
      f = "geojson")
    request <- httr2::url_build(myurl)
    shp <- sf::st_read(request) # st_read returns data.frame, read_sf returns tibble
    if ("GEOID" %in% names(shp) && !"FIPS" %in% names(shp)) shp$FIPS <- shp$GEOID

    ### ensure original rows ####
    # original sort order, and ensure NROW(shp) output is same as length(fips) input
    # retain only 1 row per input fips (even if invalid FIPS or valid FIPS lacking downloaded boundaries)
    shp <- shp[match(fips, shp$FIPS), ]
    shp$FIPS <- fips # now include the original fips in output even for rows that came back NA / empty polygon

    shp <- shapefile_dropcols(shp)
    shp <- shapefile_addcols(shp)
    shp <- shapefile_sortcols(shp)
    return(shp)
  }
}
########################### # ########################### # ########################### # ########################### #

#                                                  tracts  ####

#' Get tract boundaries, via API, to map them
#'
#' @details This is useful mostly for small numbers of tracts.
#'   The EJScreen map services provide other ways to map tracts and see EJScreen data.
#' @param fips one or more FIPS codes as 11-character strings in a vector
#' @param outFields can be "*" for all, or can be
#'   just a vector of variables that particular service provides, like FIPS, SQMI, POPULATION_2020, etc.
#' @param myservice URL of feature service to get shapes from,
#'   (or, but not yet implemented, "cartographic" or "tiger" to use approx or slow/accurate bounds from tidycensus and tigris packages).
#' @seealso [shapes_from_fips()]
#' @return spatial object via [sf::st_read()] # sf-data.frame, not sf-tibble like [sf::read_sf()]
#'
#' @keywords internal
#'
shapes_tract_from_tractfips <- function(fips, outFields = c("FIPS", "STATE_ABBR", "SQMI"),
                                        myservice = c(
                                          shapes_acs_boundary_service("tract"),
                                          "cartographic", "tigris")[1]) {

  if (myservice[1] %in% c("cartographic", "tiger")) {

    # see code in shapes_counties_from_countyfips() to possibly add those options

    warning("only arcgis service supported here for tracts currently, so using that")
    myservice <- shapes_acs_boundary_service("tract")
  }

  outFields <- paste0(outFields, collapse = ',')

  if (is.null(myservice)) {
    myservice <- shapes_acs_boundary_service("tract")
  }
  expectedtype = 'tract'

  ftype = fipstype(fips)
  if (all(is.na(ftype))) {
    warning('no valid fips')
    return(NULL)
  }
  if (!all(ftype[!is.na(ftype)] %in% expectedtype)) {
    stop("expected all valid fips to be for", expectedtype)
  }
  fips = fips_lead_zero(fips)
  fips = fips[fips_valid(fips)]
  if (length(fips) == 0) {stop('no valid fips')}

  if (length(fips) > 50) {
    ## (loop if over 50 fips) ####
    # The API does let you get >50 at once but instead of figuring out that syntax, this function works well enough
    batchsize <- 50
    batches <- 1 + (length(fips) %/% batchsize)
    # ***  add code here to handle 50 at a time and assemble them
    out <- list()
    for (i in 1:batches) {
      first <- 1 + ((i - 1) * batchsize)
      last <- min(first + batchsize - 1, length(fips))
      out[[i]] <- shapes_tract_from_tractfips(fips[first:last], outFields = outFields, myservice = myservice)
    }
    out <- do.call(rbind, out)
    return(out)
    # warning("Cannot get so many blockgroup shapes in one query, via this API, as coded! Using first 50 only.")
    # fips <- fips[1:50]
  }

  if (grepl("ejscreen", myservice, ignore.case = TRUE)) {FIPSVARNAME <- "ID"} else {FIPSVARNAME <- "FIPS"}
  if (shapes_is_census_service(myservice)) {
    FIPSVARNAME <- "GEOID"
    outFields <- "*" # Census schema is normalized below by shapefile_addcols().
  }
  myurl <- httr2::url_parse(myservice)
  myurl$query <- list(
    where = paste0(paste0(FIPSVARNAME, "='", fips, "'"), collapse = " OR "),  ########################### #
    outFields = outFields,
    returnGeometry = "true",
    f = "geojson")
  request <- httr2::url_build(myurl)
  shp <- sf::st_read(request) # data.frame not tibble
  if ("GEOID" %in% names(shp) && !"FIPS" %in% names(shp)) shp$FIPS <- shp$GEOID

  ## ensure original rows ####
  # original sort order, and ensure NROW(shp) output is same as length(fips) input
  # retain only 1 row per input fips (even if invalid FIPS or valid FIPS lacking downloaded boundaries)
  shp <- shp[match(fips, shp$FIPS), ]
  shp$FIPS <- fips # now include the original fips in output even for rows that came back NA / empty polygon

  shp <- shapefile_dropcols(shp)
  shp <- shapefile_addcols(shp)
  shp <- shapefile_sortcols(shp)
  return(shp)
}
########################### # ########################### # ########################### # ########################### #

#                                                  blockgroups ####

#' Get blockgroups boundaries, via API, to map them
#'
#' @details Service URLs query only requested blockgroups. For large selections,
#'   "cartographic" and "tiger" use cached state boundary files through tigris.
#'   Cartographic boundaries are generalized for fast overview maps; full
#'   TIGER/Line boundaries retain detail for spatial work. The existing URL
#'   default follows the active ACS vintage; explicit URLs retain their source.
#' @param bgfips one or more blockgroup FIPS codes as 12-character strings in a vector
#' @param outFields can be "*" for all, or can be
#'   just a vector of variables that particular service provides, like FIPS, SQMI, POPULATION_2020, etc.
#' @param myservice URL of feature service to get shapes from.
#'
#'   "https://services.arcgis.com/cJ9YHowT8TU7DUyn/ArcGIS/rest/services/
#'   EJScreen_2_21_US_Percentiles_Block_Groups/FeatureServer/0/query"
#'
#'   for example provides EJScreen indicator values, NPL_CNT, TSDF_CNT, EXCEED_COUNT_90, etc.
#' @param year Boundary year for the tigris options; NULL uses [acs_endyear()].
#'   Ignored for service URLs, whose vintage is controlled by the service.
#' @seealso [shapes_from_fips()]
#' @return An sf data.frame with standard EJAM metadata and input FIPS ordering.
#'   With a tigris source, outFields supports the standard EJAM fields, or "*"
#'   for all standard fields. ArcGIS-specific fields require a service URL.
#'
#' @keywords internal
#'
shapes_blockgroups_from_bgfips <- function(bgfips = '010890029222', outFields = c("FIPS", "STATE_ABBR", "SQMI"),
                                           myservice = c(
                                             shapes_acs_boundary_service("blockgroup"),
                                             paste0("https://services.arcgis.com/P3ePLMYs2RVChkJx/ArcGIS/rest/services/",
                                                    "USA_Block_Groups/FeatureServer/0/query"), # token required?
                                             "cartographic", "tiger")[1],
                                           year = NULL
) {

  outFields <- paste0(outFields, collapse = ',')

  # for a vector of blockgroup FIPS, use arcgis API to obtain map boundaries of just those blockgroups

  fips = bgfips

  expectedtype = 'blockgroup'

  ftype = fipstype(fips)
  if (all(is.na(ftype))) {
    warning('no valid fips')
    # return an empty table? ***
    return(NULL)
  }

  if (!all(ftype[!is.na(ftype)] %in% expectedtype)) {
    stop("expected all valid fips to be for", expectedtype)
  }
  fips = fips_lead_zero(fips)
  fips = fips[fips_valid(fips)]
  if (length(fips) == 0) {warning('no valid fips'); return(NULL)}

  if (myservice[1] %in% c("cartographic", "tiger")) {
    standard_fields <- c("FIPS", "STATE_ABBR", "SQMI", "fipstype", "pop",
                         "NAME", "STATE_NAME", "POP_SQMI", "geometry")
    requested <- trimws(strsplit(outFields, ",", fixed = TRUE)[[1]])
    if (any(!requested %in% c("*", standard_fields))) {
      stop("ArcGIS-specific outFields require a service URL, not a tigris source", call. = FALSE)
    }
    shp <- shapes_blockgroups_from_tigris_bgfips(unique(fips), year = year,
                                                 cb = myservice[1] == "cartographic")
    # Rejoin after downloading unique IDs so duplicates and missing polygons
    # retain the same positions as in the service path.
    if (!nrow(shp)) shp <- shapes_empty_table(fips)
    shp <- shp[match(fips, shp$FIPS), , drop = FALSE]
    shp$FIPS <- fips
    shp <- shapefile_dropcols(shp)
    shp <- shapefile_addcols(shp)
    return(shapefile_sortcols(shp))
  }

  if (length(fips) > 50) {
    ## (loop if over 50 fips) ####
    # The API does let you get >50 at once but instead of figuring out that syntax, this function works well enough
    batchsize <- 50
    batches <- ceiling(length(fips) / batchsize)
    # ***  add code here to handle 50 at a time and assemble them
    out <- list()
    for (i in 1:batches) {
      first <- 1 + ((i - 1) * batchsize)
      last <- min(first + batchsize - 1, length(fips))
      out[[i]] <- shapes_blockgroups_from_bgfips(fips[first:last], outFields = outFields, myservice = myservice, year = year)
    }
    out <- do.call(rbind, out)
    return(out)
    # warning("Cannot get so many blockgroup shapes in one query, via this API, as coded! Using first 50 only.")
    # fips <- fips[1:50]
  }

  if (grepl("ejscreen", myservice, ignore.case = TRUE)) {FIPSVARNAME <- "ID"} else {FIPSVARNAME <- "FIPS"}
  if (shapes_is_census_service(myservice)) {
    FIPSVARNAME <- "GEOID"
    outFields <- "*" # Census schema is normalized below by shapefile_addcols().
  }
  myurl <- httr2::url_parse(myservice)
  myurl$query <- list(
    where = paste0(paste0(FIPSVARNAME, "='", fips, "'"), collapse = " OR "),  ########################### #
    outFields = outFields,
    returnGeometry = "true",
    f = "geojson")
  request <- httr2::url_build(myurl)
  shp <- sf::st_read(request) # data.frame not tibble
  if ("GEOID" %in% names(shp) && !"FIPS" %in% names(shp)) shp$FIPS <- shp$GEOID

  # # ensure all via shapes_from_fips() have a FIPS colname
  if ("GEOID" %in% names(shp) && !("FIPS" %in% names(shp))) {
    shp$FIPS <- shp$GEOID
  }

  ## ensure original rows ####
  # original sort order, and ensure NROW(shp) output is same as length(fips) input
  # retain only 1 row per input fips (even if invalid FIPS or valid FIPS lacking downloaded boundaries)
  shp <- shp[match(fips, shp$FIPS), ]
  shp$FIPS <- fips # now include the original fips in output even for rows that came back NA / empty polygon

  shp <- shapefile_dropcols(shp)
  shp <- shapefile_addcols(shp)
  shp <- shapefile_sortcols(shp)
  return(shp)
}
########################### # ########################### # ########################### # ########################### #


#                                                  places/ cities ####


####################################################### #
## examples
#
# place_st = c("Port Chester, NY", "White Plains, NY", "New Rochelle, NY")
# shp = shapes_places_from_placenames(place_st)
#
# out <- ejamit(shapefile = shp)
# map_shapes_leaflet(shapes = shp,
#                    popup = popup_from_ejscreen(out$results_bysite))
# ejam2excel(out, save_now = F, launchexcel = T)

#   fips = fips_place_from_placename("Port Chester, NY")
# seealso [shapes_places_from_placefips()] [shapes_places_from_placenames()]
#   [fips_place2placename()] [fips_place_from_placename()] [censusplaces]

# also see
#  https://www2.census.gov/geo/pdfs/reference/GARM/Ch9GARM.pdf
#  https://www2.census.gov/geo/pdfs/maps-data/data/tiger/tgrshp2023/TGRSHP2023_TechDoc_Ch3.pdf
#  https://github.com/walkerke/tigris?tab=readme-ov-file#readme
#  https://walker-data.com/census-r/census-geographic-data-and-applications-in-r.html#tigris-workflows
#
# For residential population data (optionally pre-joined to tigris geometries), see the tidycensus package.
# NAD 1983 is what the tigris pkg uses -- it only returns feature geometries for US Census data that default to NAD 1983 (EPSG: 4269) coordinate reference system (CRS).
#   For help deciding on appropriate CRS, see the crsuggest package.

## used by name2fips or fips_from_name
# see https://www2.census.gov/geo/pdfs/reference/GARM/Ch9GARM.pdf
####################################################### #

#' Get shapefiles/ boundaries of census places like cities
#'
#' @param fips vector of 7-digit City/town/CDP codes as in the fips column of the [censusplaces] dataset
#' @details Codes not found in the Census places file are looked up in the
#'   county subdivisions file for the same year. Many towns and townships,
#'   especially in New England, NY, NJ, PA, and the Midwest, are county
#'   subdivisions rather than Census places. A warning names any valid code
#'   that still has no boundary, with its year. Its row retains empty geometry;
#'   no older vintage is substituted.
#' @param myservice only 'tiger' is implemented as source of boundaries, using the tigris package
#' @param year Boundary year for [tigris::places()]; NULL (the default) uses
#'   the calendar-predicted latest TIGER/Line places vintage, assuming an
#'   October 14 annual release without checking publication,
#'   independently of [acs_endyear()] and the installed tigris default.
#'   Set an explicit year to reproduce a particular vintage.
#' @seealso [shapes_from_fips()]
#' @return spatial data.frame for mapping
#'
#' @keywords internal
#'
shapes_places_from_placefips <- function(fips, myservice = 'tiger', year = NULL) {

  if (is.null(year)) {year <- shapes_places_default_year()}
  expectedtype <- 'city'

  # handle invalid fips ####
  suppressWarnings({
    fips <- fips_lead_zero(fips)        # we want this even though it gets done again within fipstype() and fips_valid()
    ftype <- fipstype(fips)             # we want this even though it does fips_lead_zero() again
    ok <- fips_valid(fips)
    validfips <- fips[ok] # we want this even though it does fips_lead_zero() and fipstype() again
  })
  # if ALL fips are invalid
  if (all(!ok) || length(validfips) == 0 || length(fips) == 0) { # valid is stricter than is.na(fipstype(fips)), since those NA fipstype are always called invalid.
    warning('no valid fips')
    return(shapes_empty_table(fips[!ok]))
  }
  # if at least some are valid, but valid ones are not all of this 1 expected type like "city"
  #
  if (!all(ftype[fips %in% validfips] %in% expectedtype)) {
    # if any are an unexpected type, like not "city" when expecting "city",
    # maybe want to return all rows but only fill in the ones of expected type?
    stop("expected all valid fips to be for ", expectedtype)
  }

  ST <- unique(fips2state_abbrev(fips[ok])) # added later by shapefile_addcols() but needed here to download right states

  # >>> check if census api key available *** ####
  if (nchar(Sys.getenv("CENSUS_API_KEY")) == 0) {
    warning("envt var CENSUS_API_KEY not found - tigris/Census now require a Census API key and tigris::places() will error without one. Set it with tidycensus::census_api_key(\"YOUR KEY\", install = TRUE) - see ?tidycensus::census_api_key  ")
  }

  # Downloads ALL places in relevant STATES...  and last step will drop unrequested places
  if (myservice[1] == 'tiger') {
    shp <- tigris::places(na.omit(ST), year = year)
  } else {
    warning('other sources of boundaries not implemented, so using default')
    shp <- tigris::places(na.omit(ST), year = year)
  }

  # # ensure all via shapes_from_fips() have a FIPS colname
  if ("GEOID" %in% names(shp) && !("FIPS" %in% names(shp))) {
    shp$FIPS <- shp$GEOID
  }

  ## towns and townships: county subdivisions ####
  # Many entries in censusplaces, especially in New England, NY, NJ, PA, and the
  # Midwest, are county subdivisions (minor civil divisions), not Census places,
  # so they are not in the places file. Look up any still-missing codes there (#672).
  missing_fips <- setdiff(unique(validfips), shp$FIPS)
  if (length(missing_fips) > 0) {
    cousub <- shapes_cousub_from_placefips(missing_fips, year = year)
    if (NROW(cousub) > 0) {
      common <- intersect(c("NAME", "NAMELSAD", "FIPS"), names(shp))
      cousub <- sf::st_transform(cousub, sf::st_crs(shp))
      shp <- rbind(shp[, common], cousub[, common])
    }
  }
  ## ensure original rows ####
  # original sort order, and ensure NROW(shp) output is same as length(fips) input
  # retain only 1 row per input fips (even if invalid FIPS or valid FIPS lacking downloaded boundaries)
  shp <- shp[match(fips, shp$FIPS), ]
  shp$FIPS <- fips # now include the original fips in output even for rows that came back NA / empty polygon

  shapes_warn_missing_place_boundaries(shp[ok, ], fips[ok], year)

  shp <- shapefile_dropcols(shp)
  shp <- shapefile_addcols(shp)
  shp <- shapefile_sortcols(shp)
  rownames(shp) <- NULL
  return(shp)
}

# Towns and townships that are county subdivisions (minor civil divisions), not
# Census places. Their censusplaces code is state FIPS + COUSUBFP, which is
# unique within a state (#672). A subdivision that spans counties has one row
# per county in the Census file, so its pieces are merged into one shape.
shapes_cousub_from_placefips <- function(fips, year) {
  pieces <- lapply(unique(substr(fips, 1, 2)), function(stfips) {
    cs <- tryCatch(tigris::county_subdivisions(stfips, year = year, progress_bar = FALSE),
                   error = function(e) NULL)
    if (!inherits(cs, "sf") || !all(c("STATEFP", "COUSUBFP") %in% names(cs))) return(NULL)
    # COUSUBFP 00000 is Census's "County subdivisions not defined" (mostly water),
    # not a real town, even though censusplaces lists codes like 3600000.
    cs <- cs[!cs$COUSUBFP %in% "00000", ]
    id <- paste0(cs$STATEFP, cs$COUSUBFP)
    ids <- intersect(unique(fips), id)
    if (length(ids) == 0) return(NULL)
    geoms <- lapply(ids, function(x) {
      g <- sf::st_geometry(cs)[id == x]
      if (length(g) == 1L) g else tryCatch(sf::st_union(g), error = function(e) sf::st_combine(g))
    })
    first <- match(ids, id)
    sf::st_sf(NAME = cs$NAME[first], NAMELSAD = cs$NAMELSAD[first], FIPS = ids,
              geometry = do.call(c, geoms))
  })
  pieces <- Filter(Negate(is.null), pieces)
  if (length(pieces) == 0) return(NULL)
  do.call(rbind, pieces)
}
####################################################### #
####################################################### #

# predict / guess which vintage of TIGER/Line Shapefiles are the most recent published

predicted_latest_year_available <- function(asofsysdate = Sys.Date(),
                                            predicted_release_dates = paste0(2022:2036, "-10-14")) {
  # may be used by shapes_places_default_year()

  asofsysdate <- as.Date(asofsysdate)
  predicted_release_dates <- as.Date(predicted_release_dates)
  if (length(asofsysdate) != 1L || is.na(asofsysdate)) {
    stop("asofsysdate must be one non-missing date", call. = FALSE)
  }
  if (!length(predicted_release_dates) || anyNA(predicted_release_dates)) {
    stop("predicted_release_dates must contain non-missing dates", call. = FALSE)
  }
  valid_years <- as.integer(format(predicted_release_dates, "%Y"))
  eligible <- predicted_release_dates <= asofsysdate
  if (!as.integer(format(asofsysdate, "%Y")) %in% valid_years || !any(eligible)) {
    return(NA_integer_)
  }
  return(as.integer(format(max(predicted_release_dates[eligible]), "%Y")))

  # e.g., predicted_latest_year_available(asofsysdate = "2023-10-13") returns 2022
  # based on predicted release dates of 2022-10-14, 2023-10-14, 2024-10-14, etc.
  # based on the 2026 release of TIGER boundaries data
  # The 2026 TIGER/Line Shapefiles were released on October 14, 2026.
  # Latest published TIGER/Line vintage verified on 2026-10-20:
  # https://www.census.gov/geographies/mapping-files/time-series/geo/tiger-line-file.2026.html
}
############################ #

shapes_places_default_year <- function() {
  # This is a calendar estimate, not a publication check. Explicit years remain
  # available for reproducibility or when the predicted release is unavailable.
  year <- predicted_latest_year_available()
  if (is.na(year)) {
    stop("Cannot predict the places boundary year from the configured release calendar; supply an explicit year.",
         call. = FALSE)
  }
  year
}
############################ #

shapes_warn_missing_place_boundaries <- function(shp, fips, year) {
  empty <- sf::st_is_empty(shp)
  missing_fips <- unique(fips[is.na(empty) | empty])
  if (length(missing_fips)) {
    warning("No place boundary found for FIPS ", paste(missing_fips, collapse=", "),
            " in TIGER/Line ", year, ". Returning empty geometry for these places; ",
            "use an explicit older year if appropriate.", call.=FALSE)
  }
  invisible(NULL)
}
############################ #

## NOT USED

shapes_places_from_placenames <- function(place_st, year = NULL) {

  if (is.null(year)) {year <- shapes_places_default_year()}

  # name2fips()  uses fips_place_from_placename()

  ## input here is in the format of place_st as is created from the censusplaces table
  ##   columns  placename  and ST field
  ##   so it has lower case "city" for example like "Denver city" or "Funny River CDP"
  ## which is sometimes slightly different than found in TIGRIS places table
  ##  column NAMELSAD   and stateabbrev ST would be based on STATEFP field
  ## and "NAMELSAD' differs from the "NAME" column (e.g., Hoboken vs Hoboken city)

  # place_st = c('denver city, co',  "new york city, ny" )

  fips = fips_place_from_placename(place_st)  # get FIPS of each place

  ftype = fipstype(fips)
  if (all(is.na(ftype))) {
    warning('no valid fips')
    return(NULL)
  }
  fips = fips_lead_zero(fips)
  fips = fips[fips_valid(fips)]
  if (length(fips) == 0) {stop('no valid fips')}

  st = censusplaces$ST[match(as.integer(fips), censusplaces$fips)]
  # as.numeric since not stored with leading zeroes there !

  tp = tigris::places(unique(st), year = year)  # DOWNLOAD THE BOUNDARIES of all places in an ENTIRE STATE, for EACH STATE REQUIRED HERE
  shp = tp[match(fips, tp$GEOID), ] # use FIPS of each place to get boundaries
  shp$FIPS <- fips
  shapes_warn_missing_place_boundaries(shp, fips, year)

  shp <- shapefile_dropcols(shp)
  shp <- shapefile_addcols(shp)
  shp <- shapefile_sortcols(shp)
  return(shp)
}
####################################################### #
# .------
# empty table if all fips invalid ####

# helper to return spatial data.frame of empty polygons, 1 per input fips,
# same shape as one possible output of shapes_from_fips() and its helpers like shapes_tract_from_tractfips()
# based on structure of normal output of shapes_places_from_placefips() specifically,
# as is done for anytime 1 or some or all rows are invalid fips

shapes_empty_table <- function(fips) {

  empty_polygon_template <-structure(list(
    STATEFP = NA_character_, PLACEFP = NA_character_, PLACENS = NA_character_, GEOID = NA_character_, GEOIDFQ = NA_character_,
    NAME = NA_character_, NAMELSAD = NA_character_, LSAD = NA_character_, CLASSFP = NA_character_, PCICBSA = NA_character_, MTFCC = NA_character_,
    FUNCSTAT = NA_character_, ALAND = NA_real_, AWATER = NA_real_, INTPTLAT = NA_character_, INTPTLON = NA_character_,
    geometry = structure(
      list(structure(list(), class = c("XY", "MULTIPOLYGON", "sfg"))),
      class = c("sfc_MULTIPOLYGON", "sfc"), precision = 0,
      bbox = structure(c(xmin = NA_real_, ymin = NA_real_, xmax = NA_real_, ymax = NA_real_), class = "bbox"),
      crs = structure(list(
        input = "NAD83",
        wkt = "GEOGCRS[\"NAD83\",\n    DATUM[\"North American Datum 1983\",\n        ELLIPSOID[\"GRS 1980\",6378137,298.257222101,\n            LENGTHUNIT[\"metre\",1]]],\n    PRIMEM[\"Greenwich\",0,\n        ANGLEUNIT[\"degree\",0.0174532925199433]],\n    CS[ellipsoidal,2],\n        AXIS[\"latitude\",north,\n            ORDER[1],\n            ANGLEUNIT[\"degree\",0.0174532925199433]],\n        AXIS[\"longitude\",east,\n            ORDER[2],\n            ANGLEUNIT[\"degree\",0.0174532925199433]],\n    ID[\"EPSG\",4269]]"),
        class = "crs"), n_empty = 1L),
    FIPS = NA_character_
  ), sf_column = "geometry",
  agr = structure(
    c(STATEFP = NA_integer_, PLACEFP = NA_integer_, PLACENS = NA_integer_,
      GEOID = NA_integer_, GEOIDFQ = NA_integer_, NAME = NA_integer_, NAMELSAD = NA_integer_,
      LSAD = NA_integer_, CLASSFP = NA_integer_, PCICBSA = NA_integer_, MTFCC = NA_integer_, FUNCSTAT = NA_integer_,
      ALAND = NA_integer_, AWATER = NA_integer_, INTPTLAT = NA_integer_, INTPTLON = NA_integer_,
      FIPS = NA_integer_),
    levels = c("constant", "aggregate", "identity"), class = "factor"),
  tigris = "place", row.names = "NA", class = c("sf", "data.frame"))
  # create an output table where NROW() is length of fips vector, but entries are NA values except the FIPS column
  empty_polygons_table <- empty_polygon_template[1:length(fips), ]
  empty_polygons_table$FIPS <- fips

  empty_polygons_table <- shapefile_dropcols(empty_polygons_table)
  empty_polygons_table <- cbind(empty_polygons_table, STATE_ABBR = NA, STATE_NAME = NA, SQMI = NA, POP_SQMI = NA)
  # empty_polygons_table <- shapefile_addcols(empty_polygons_table)  #   would try to calculate and add STATE_ABBR, STATE_NAME, SQMI, POP_SQMI
  empty_polygons_table <- shapefile_sortcols(empty_polygons_table)
  return(empty_polygons_table)
}
####################################################### #
# add, drop, reorder columns of sf ####
################## # ################## # ################## #


# utility to drop some less useful columns from spatial data.frame

# eg,
# shp <- shapefile_dropcols(shp)
# shp <- shapefile_addcols(shp)
# shp <- shapefile_sortcols(shp)

# utility to repair the "sf_column" attribute of a spatial data.frame
#
# Defensive: if attr(shp, "sf_column") is NA, missing, or names a column that
# does not hold the geometry, sf::st_drop_geometry() and sf's `$<-`/`[[<-`
# fail with "missing value where TRUE/FALSE needed" (sf tests i == NA).
# Point it back at whichever column actually holds the sfc geometry.

shapefile_fix_sf_column <- function(shp) {

  if (!inherits(shp, "sf")) {return(shp)}
  # Load sf so its `[` method is registered before the callers subset shp.
  # Without it, an installed EJAM falls back to `[.data.frame`, which drops
  # sf_column and turns the geometry into a plain list (see #610).
  requireNamespace("sf", quietly = TRUE)
  sfcol <- attr(shp, "sf_column")
  if (length(sfcol) == 1 && !is.na(sfcol) && sfcol %in% colnames(shp) &&
      inherits(.subset2(shp, sfcol), "sfc")) {
    return(shp) # already valid -- names a column that really holds geometry
  }
  isgeom <- vapply(shp, function(z) inherits(z, "sfc"), logical(1))
  if (!any(isgeom)) {return(shp)} # nothing to point at
  attr(shp, "sf_column") <- colnames(shp)[which(isgeom)[1]]
  return(shp)
}
################## # ################## # ################## #

shapefile_dropcols <- function(shp,
                               dropthese = c('STATEFP', 'PLACEFP', 'PLACENS', 'GEOID', 'GEOIDFQ',
                                             'REGION' ,'DIVISION' , 'STATENS', 'STUSPS' ,
                                             'LSAD', 'CLASSFP', 'PCICBSA', 'MTFCC', 'FUNCSTAT',
                                             'ALAND', 'AWATER', 'INTPTLAT', 'INTPTLON')
) {
  # drop less useful columns.
  # repair before subsetting as well as after: sf's `[` validates sf_column
  # on the way in, and can leave it NA on the way out
  shp <- shapefile_fix_sf_column(shp)
  shapefile_fix_sf_column(shp[, setdiff(colnames(shp), dropthese)])
}
################## # ################## # ################## #

# utility to add some useful columns to spatial data.frame

# eg,
# shp <- shapefile_dropcols(shp)
# shp <- shapefile_addcols(shp)
# shp <- shapefile_sortcols(shp)

shapefile_addcols <- function(shp, addthese = c('fipstype', 'pop', 'NAME', 'STATE_ABBR', 'STATE_NAME', 'SQMI', 'POP_SQMI'),
                              fipscolname = "FIPS", popcolname = "pop", overwrite = FALSE) {

  # every column added below goes through sf's `$<-`, which reads
  # attr(shp, "sf_column") -- so make sure that attribute is usable first
  shp <- shapefile_fix_sf_column(shp)

  if (!overwrite) {
    # could warn that user asked to add one that is already there but overwrite is FALSE so it will not get recalculated
    if (length(intersect(addthese, colnames(shp))) > 0) {
      ## not really useful msg
      # message("These already exist and will not be overwritten since overwrite=FALSE: ", paste0(intersect(addthese, colnames(shp)), collapse=", "))
    }
    addthese <- setdiff(addthese, colnames(shp))
  }

  # figure out the FIPS column, get it as a vector
  if (fipscolname %in% colnames(shp)) {
    fipsvector <- as.vector(shp[[fipscolname]]) # fipscolname was found
  } else {
    if ("fips" %in% fipscolname) {
      fipsvector <- as.vector(shp[['fips']]) # use "fips" lowercase since cant find fipscolname
    } else {
      if ("fips" %in% fixnames_aliases(colnames(shp))) {  # use 1st column that is an alias for fips
        warning(fipscolname, "is not a column name in shp, so using a column that seems to be an alias for FIPS")
        fipsvector <- as.vector(shp[[which(fixnames_aliases(colnames(shp)) == "fips")[1]]])
      } else {
        warning("cannnot find a column that can be identified as the FIPS, so using NA for columns like STATE_ABBR or STATE_NAME")
        fipsvector <- rep(NA, nrow(shp)) # NA for all rows
      }
    }
  }
  suppressWarnings({
    ftype <- fipstype(fipsvector)
  })
  if ('fipstype' %in% addthese) {
    suppressWarnings({
      shp$fipstype <- fipstype(fipsvector) # NA if fips is NA
    })
  }
  if ('NAME' %in% addthese) {
    suppressWarnings({
      shp$NAME <- fips2name(fipsvector) # NA if fips is NA
    })
  }
  if ('STATE_ABBR' %in% addthese) {
    suppressWarnings({
      shp$STATE_ABBR <- fips2stateabbrev(fipsvector) # NA if fips is NA
    })
  }
  if ('STATE_NAME' %in% addthese) {
    suppressWarnings({
      shp$STATE_NAME <- fips2statename(fipsvector) # NA if fips is NA
    })
  }
  if ('pop' %in% addthese) {
    suppressWarnings({
      shp$pop <- fips2pop(fipsvector) # NA for city type
    })
  }
  if ('SQMI' %in% addthese) {
    if (all(ftype %in% "blockgroup") &&
        all(c("arealand", "areawater") %in% names(blockgroupstats))) {
      # The general area helper aggregates constituent blockgroups separately
      # for each FIPS. Here every row is already one blockgroup, so a single
      # lookup gives the same ACS land area without thousands of full-table scans.
      land <- blockgroupstats$arealand[match(fipsvector, blockgroupstats$bgfips)]
      land[is.na(land)] <- 0 # same as the general helper's sum(..., na.rm = TRUE)
      shp$SQMI <- convert_units(land, from = "sqmeter", towhat = "sqmi")
    } else {
      shp$SQMI <- area_sqmi_from_fips(fipsvector, download_city_fips_bounds = FALSE, download_noncity_fips_bounds = FALSE)
    }
    shp$SQMI[ftype %in% "city" & !is.na(ftype)] <- area_sqmi_from_shp(shp[ftype %in% "city" & !is.na(ftype), ]) # *** check the numbers
    shp$SQMI <- round(shp$SQMI, 2)
  }

  if ('POP_SQMI' %in% addthese) {
    if ('SQMI' %in% colnames(shp)) {
      sqmi = shp$SQMI
    } else {
      sqmi = area_sqmi_from_shp(shp)
    }
    if (popcolname %in% colnames(shp)) {
      pop = as.vector(shp[[popcolname]])
      shp$POP_SQMI <- ifelse(sqmi == 0, NA, pop / sqmi)
      shp$POP_SQMI <- round(shp$POP_SQMI, 2)
    } else {
      warning("Cannot find a column that can be identified as the population, so using NA for POP_SQMI")
      shp$POP_SQMI <- NA
    }
  }

  return(shp)
}
################## # ################## # ################## #

# eg,
# shp <- shapefile_dropcols(shp)
# shp <- shapefile_addcols(shp)
# shp <- shapefile_sortcols(shp)


shapefile_sortcols <- function(x,
                               putfirst = c("FIPS", "fipstype", "NAME", "ST", "STATE_ABBR", "STATE_NAME", "pop", "pop_est", "pop_moe", "SQMI", "POP_SQMI"),
                               putlast = c("geometry")) {

  x <- shapefile_fix_sf_column(x)
  x <- relocate(x, intersect(putfirst, names(x)), .before = 1)
  x <- relocate(x, intersect(putlast, names(x)), .after = last_col())
  return(shapefile_fix_sf_column(x))
}
################## # ################## # ################## #

shapefile_sortcols2 = function(x,
                               putfirst = c("FIPS", "fipstype", "NAME", "ST", "STATE_ABBR", "STATE_NAME", "pop", "pop_est", "pop_moe", "SQMI", "POP_SQMI"),
                               putlast = c("geometry")) {

  x <- shapefile_fix_sf_column(x)
  shapefile_fix_sf_column(
    x[, c(intersect(putfirst, names(x)), setdiff(names(x), c(putfirst, putlast)), intersect(putlast, names(x)))])
}

# Fetch only geometry; validation, row restoration, and metadata belong to
# shapes_blockgroups_from_bgfips(). tigris caches one file per state and year.
shapes_blockgroups_from_tigris_bgfips <- function(bgfips, year = NULL, cb = TRUE) {

  if (!is.character(bgfips) || !length(bgfips) || anyNA(bgfips) ||
      any(!grepl("^[0-9]{12}$", bgfips)) || anyDuplicated(bgfips)) {
    stop("bgfips must contain unique twelve-character FIPS codes", call. = FALSE)
  }
  if (is.null(year)) year <- acs_endyear()
  if (length(year) != 1L || is.na(year) ||
      !grepl("^[0-9]{4}$", as.character(year))) {
    stop("year must be one four-digit Census boundary year", call. = FALSE)
  }
  if (!is.logical(cb) || length(cb) != 1L || is.na(cb)) {
    stop("cb must be TRUE or FALSE", call. = FALSE)
  }
  if (!requireNamespace("tigris", quietly = TRUE)) {
    stop("Install tigris to download blockgroup boundaries, or supply shp", call. = FALSE)
  }
  previous_options <- options(tigris_use_cache = TRUE)
  on.exit(options(previous_options), add = TRUE)
  states <- unique(substr(bgfips, 1, 2))
  pieces <- lapply(states, function(state) {
    shp <- tigris::block_groups(state = state, year = as.integer(year), cb = cb,
                                class = "sf", progress_bar = FALSE)
    if (!inherits(shp, "sf") || is.na(sf::st_crs(shp))) {
      stop("Downloaded boundaries must be sf polygons with a known CRS", call. = FALSE)
    }
    idcolumn <- intersect(c("GEOID", "GEOID20", "GEOID10"), names(shp))[1]
    if (is.na(idcolumn)) stop("Downloaded boundaries have no blockgroup GEOID", call. = FALSE)
    ids <- as.character(shp[[idcolumn]])
    keep <- ids %in% bgfips
    if (anyDuplicated(ids[keep])) stop("Downloaded boundaries have duplicate GEOIDs", call. = FALSE)
    sf::st_sf(FIPS = ids[keep], geometry = sf::st_geometry(shp)[keep])
  })
  nonempty <- vapply(pieces, nrow, integer(1)) > 0L
  if (!any(nonempty)) return(pieces[[1]])
  pieces <- pieces[nonempty]
  if (length(pieces) == 1L) return(pieces[[1]])
  do.call(rbind, pieces)
}
