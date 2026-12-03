######################################################### #
## if sourcing this function for standalone use outside EJAM package, need these:
# require(geojsonsf)
# require(httr2)
# require(jsonlite)
# require(htmltools)
# require(rlang)
# require(utils)
# require(mapview) # for examples
# require(sf) # for examples
## and the EJAM package would be needed for the last few examples

#' Get EJScreen community report or data via the EJAM API
#'
#' @details
#' This is a utility, a wrapper function to make API calls for data or report from the EJAM API.
#' Note this function would be most useful to an R user who does NOT have EJAM installed.
#' Anyone who already has the EJAM package installed
#' can more quickly and flexibly get reports directly locally via
#' [ejamit()] for the "data", and [ejam2report()] for the "report".
#' The API call provides fewer features/options.
#'
#' This function requires the geojsonsf, httr2, jsonlite, htmltools, rlang, and utils packages.
#'
#' For the "report" endpoint,
#' the EJAM package version of this function uses [url_ejamapi()] and related helper functions
#' to convert the parameters to a URL for the API as a GET request to obtain an HTML report.
#'
#'
#' @seealso [url_ejamapi()] for building API request URLs, [url_ejamapp()] for
#'   deep links that launch the live *app* pre-loaded, and [url_package()] (type
#'   "api") for the single-sourced API base URL. See also the `dev-api` and
#'   "Defaults and Custom Settings for the Web App" articles.
#'
#' @param lat,lon Coordinates of point(s) for analysis of residents nearby.
#'   To specify point(s), provide either lat and lon, or sites, or sitepoints --
#'   they are alternative ways to specify point(s).
#'   For the "report" endpoint you may specify one or more points; pass
#'   sitenumber=0 (via ...) for an aggregate multisite report over all of them
#'   (otherwise the default is a single-site report on the first site).
#'   For the "data" endpoint, specify one or more points.
#' @param sites,sitepoints Only one of these should be provided - they are synonymous.
#'   Coordinates of point(s) for analysis of residents nearby.
#'   sites or sitepoints, if provided, must be a data.frame with colnames "lat" and "lon", 1 row per point.
#'   Like the sitepoints param in [url_ejamapi()]
#'
#' @param shape,shapefile  Only one of these should be provided - they are synonymous.
#'   The area of interest, as either an `sf` polygon object (auto-converted to GeoJSON) or a
#'   ready-made GeoJSON string, like the shapefile param in [url_ejamapi()].
#' @param shp alias (synonym) for shapefile/shape
#' @param zip,zipcode One or more ZIP codes (ZCTA boundaries), as a vector or
#'   comma-separated string. These are aliases; provide only one. ZIPs cannot be
#'   combined with coordinates, sites, shapefiles, or FIPS. The default ZIP buffer
#'   is zero. Leading zeroes are restored and ZIP+4 is reduced to five digits.
#' @param fips One or more FIPS codes for US Census geographies, like "050014801001".
#'   For the "data" endpoint, see the scale parameter.
#'
#' @param buffer,radius  Only one of these should be provided - they are synonymous.
#'   The buffer radius in miles,
#'   like radius param in [url_ejamapi()]
#'
#' @param geometries A boolean to indicate whether to include geometries in the output,
#'   relevant only for the "data" endpoint
#' @param scale Only used if fips is provided and the endpoint is "data".
#'   Ignored for the endpoint "report". Assuming fips is provided:
#'   - "blockgroup" returns one row for each blockgroup found within the fips
#'     (for example, all blockgroups in a County fips, which can be very many rows).
#'   - "county" returns one row for each county in a State fips, or one row for a County fips.
#'   - "state", "city" (a Census place) or "tract" returns one row for each fips as given.
#'     Every fips must be of that type: these never split or combine areas.
#'   - If scale is not specified, every fips must be a blockgroup FIPS, and each
#'     is returned as one row. For any other fips, scale must be specified:
#'     no scale is assumed, and leaving it out is an error.
#'
#' @param baseurl base API URL without the endpoint path. Defaults to `url_package("api")`,
#'   the single source of the API endpoint ([url_package()] reads the
#'   `Config/EJAM/url_api` field from DESCRIPTION).
#'   Pass a different value only to target another API (e.g. a staging server).
#'
#' @param endpoint "data", "report", or "query".
#'
#'   - "data" will return EJAM analysis data as a data.frame for one or more places, and
#'
#'   - "report" will generate the EJAM report in HTML format for one place
#'     (or PDF format if fileextension = "pdf")
#'
#'   - "query" returns a data.frame of blockgroups, filtered
#'     using parameters such as attribute="pctlowinc" for the variable name,
#'     and value=0.95 for the cutoff, filtering to only values at/above the cutoff.
#'
#' @param browse for endpoint="report", set TRUE to launch a browser to view the report
#'   (in addition to getting the html as output of the function)
#' @param save_and_return_html For when endpoint="report" and fileextension="html".
#'
#' - Setting save_and_return_html=TRUE will return htmltools::HTML() text objects
#'   and [htmltools::save_html()] can be used to save .html file(s)
#'
#' - Setting save_and_return_html=FALSE will just display the report(s) in the browser or RStudio viewer using `browseURL()`.
#'
#' @param ejamit_format set TRUE to get output formatted more like output of [ejamit()],
#'   for convenience, so it can be used as input to [ejam2report()] for example,
#'   but importantly note (until the API supports summary analysis over multiple locations)
#'   the API does not return a summary overall across sites, so results_overall will
#'   be just a placeholder, for the first site, not an overall summary across all sites.
#' @param fileextension can be "html" or "pdf", only relevant if  endpoint = "report"
#' @param ... other parameters, passed to [httr2::req_body_json()] in the "data" case,
#'   passed to [url_ejamapi()] in the "report" case, and used for the
#'   required `attribute` and `value` parameters in the "query" case
#' @param dry_run set to TRUE to see preview info about what the API call would look like.
#'
#' @examples
#' # also see ?EJAM::url_ejamapi()
#' url_ejamapi()
#' eg <- TRUE
#'
#' # one blockgroup
#' xbg1 = ejamapi(fips="050014801001", endpoint='report',
#'  dry_run=eg, browse = FALSE)
#' if (interactive()) {htmltools::html_print(xbg1)}
#'
#' # attribute-based query endpoint examples in live EJAM API
#' qreq1 <- ejamapi(
#'   endpoint = "query", attribute = "pctunemployed", value = 0.90,
#'   dry_run = eg)
#'
#' qreq2 <- ejamapi(
#'   endpoint = "query", attribute = "pctlowinc", value = 0.80,
#'   dry_run = eg)
#' if (!eg) {
#' # all blockgroups in 1 county
#' xcounty = ejamapi(fips="10001", scale="blockgroup", endpoint = "data", dry_run=eg)
#' t(xcounty[1:4,3:100])
#'
#' # 1 county as one row
#' xcounty1 = ejamapi(fips="10001", scale="county", endpoint = "data", dry_run=eg)
#'
#' # 2 states, one row each
#' xstates = ejamapi(fips=c("10", "44"), scale="state", endpoint = "data", dry_run=eg)
#'
#' # blockgroup FIPS need no scale
#' xbg2 = ejamapi(fips=c("100010401001", "100010402011"), endpoint = "data", dry_run=eg)
#'
#' # one point, report endpoint
#' xpoint1 = ejamapi(lat = 45, lon = -118,
#'   endpoint = 'report', buffer = 3.1,
#'   dry_run = eg, browse=FALSE)
#' htmltools::html_print(xpoint1[[1]])
#'
#' # multiple points, data endpoint
#' pts = data.frame(lat = c(44,45), lon = c(-117,-118))
#' y2a = ejamapi(sites = pts, buffer = 3.1, endpoint = 'data', dry_run=eg)
#' y2a[,3:14]
#'
#' # map the results
#' mapview::mapview(sf::st_as_sf(
#'  y2a[,1:15],
#'  coords = c("lon", "lat"), crs = 4286))
#'
#' # format like ejamit() output, to be able to use ejam2xyz functions
#' pts = data.frame(
#'   lat = c(37.64122, 43.92249),
#'   lon = c(-122.41065, -72.663705))
#' y2 = ejamapi(sites=pts, buffer=3.1, endpoint="data", dry_run=eg,
#'   ejamit_format = TRUE)
#' t(y2$results_bysite[,3:100])
#' # to map the results without using EJAM functions:
#' mapview::mapview(sf::st_as_sf(
#'   y2$results_bysite[,1:15],
#'   coords = c("lon", "lat"), crs = 4286))
#'
#' # using EJAM functions to see a report even if data endpoint had been used:
#' EJAM::ejam2report(y2, sitenumber = 1)
#' EJAM::ejam2report(y2, sitenumber = 2)
#' zz = EJAM::ejam2table_tall(y2, sitenumber = 2)
#' head(zz, 50)
#' }
#' @return
#'  If dry_run=TRUE
#'
#'  - for the "report" endpoint, returns the URL(s) as vector.
#'
#'  - for the "data" or "query" endpoint, returns the (one) request itself, via the httr2 package.
#'
#'  If dry_run=FALSE
#'
#'  - for the "data" endpoint, returns a data.frame, one row per site
#'    (unless ejamit_format=TRUE, in which case it returns a named list somewhat like
#'    output of `ejamit()` so it can work in some functions like `ejam2report()`).
#'
#'  - for the "query" endpoint, returns a data.frame, one row per matching blockgroup.
#'
#'  - for the "report" endpoint,
#'
#'    - if fileextension is "html" and save_and_return_html=TRUE,
#'      invisibly returns a list of html reports
#'
#'    - if fileextension is "html" and save_and_return_html=FALSE,
#'      invisibly returns a list of URLs
#'
#'    - if fileextension is "pdf", invisibly returns a list of file paths
#'
#' @param version NOT YET IMPLEMENTED. Optional EJAM version tag (e.g. "3.2024.0")
#'   sent to the API as version=<ver> so the API can be asked to serve the matching
#'   data vintage (irrelevant until a multivintage option is implemented in the API).
#'   Default is NULL here, meaning it uses the default found in [url_ejamapi()].
#'
#' @export
#'
ejamapi <- function(
    lat = NULL, lon = NULL,
    sites = NULL, sitepoints = NULL,
    shape = NULL, shapefile = NULL,
    fips = NULL,
    buffer = NULL, radius = NULL,
    geometries = FALSE,
    scale = NULL,
    baseurl = paste0(url_package("api"), "/"),   # canonical API base from DESCRIPTION Config/EJAM/url_api
    endpoint = c("data", "report", "query"),
    browse = TRUE,
    save_and_return_html = TRUE,
    ejamit_format = FALSE,
    fileextension = c("html", "pdf"),
    dry_run = FALSE,
    version = NULL,
    ...,
    zip = NULL, zipcode = NULL,
    shp = NULL   # name-only alias (synonym for shape/shapefile), after ... so it can't bind positionally
) {
  # shp is an alias (synonym) for shape/shapefile
  if (is.null(shape) && is.null(shapefile) && !is.null(shp)) {shape <- shp}
  zipcode <- zipcodes_from_input(zip, zipcode)
  if (!is.null(zipcode) && any(vapply(
      list(lat, lon, sites, sitepoints, shape, shapefile, fips),
      function(x) !is.null(x), logical(1)))) {
    stop("zip/zipcode cannot be combined with coordinates, sites, shape, or fips.")
  }

  # API repo at https://github.com/Public-Environmental-Data-Partners/EJAM-API/blob/main/rest_controller.r

  ############################################################## #

  # get parameters ####
  if (is.null(fileextension) || (length(fileextension) == 1 && fileextension %in% "")) {
    fileextension <- "html"
  }
  fileextension <- match.arg(fileextension)
  if (is.null(endpoint) || (length(endpoint) == 1 && endpoint %in% "")) {
    endpoint <- "data"
  }
  endpoint <- match.arg(endpoint)
  if (!is.null(zipcode) && endpoint == "query") {
    stop("zip/zipcode is supported for data and report, not query.")
  }
  # scale is checked below, in the data endpoint: it is used only with fips there.
  if (is.null(scale) || length(scale) == 0 || is.na(scale[1]) || !nzchar(trimws(scale[1]))) {
    scale <- NULL
  } else {
    scale <- match.arg(tolower(trimws(as.character(scale[1]))), c("blockgroup", "county", "tract", "city", "state"))
  }

  ## EJAM version tag passed to the API as version=<ver> so it can serve the matching
  ## data vintage, if/when the API implements multivintage selection.
  ## Default is NULL, so no version is sent unless the caller passes one explicitly.

  dotz = rlang::list2(...)
  if ("no_ejam" %in% names(dotz)) {
    ejam_functions_available <- !dotz$no_ejam
    # turn off if this function is extracted to use outside EJAM)
  } else {
    # differs from standalone version
    # if given no_ejam=F or if sourced standalone, only enable EJAM-package-provided helpers if they are actually available
    ejam_functions_available <- exists("url_ejamapi", mode = "function", inherits = TRUE)
  }

  maxreports <- 10
  ############################################################## #

  # sites, sitepoints, shapefile, radius ####

  # sitepoints could be an alias for sites
  if (!is.null(sitepoints) && !is.null(sites)) {
    if (all(sitepoints == sites)) {
      sitepoints <- NULL
    } else {
      stop("Only one of sitepoints or sites can be provided, not both")
    }
  }
  if (!missing(sitepoints) && !is.null(sitepoints) && (missing(sites) || is.null(sites)) ) {
    sites <- sitepoints
    sitepoints <- NULL
  }
  # shapefile could be an alias for shape
  if (!is.null(shapefile) && !is.null(shape)) {
    if (all(shapefile == shape)) {
      shapefile <- NULL
    } else {
      stop("Only one of shapefile or shape can be provided, not both")
    }
  }
  if (!missing(shapefile) && !is.null(shapefile) && (missing(shape) || is.null(shape)) ) {
    shape <- shapefile
    shapefile <- NULL
  }
  # radius could be an alias for buffer
  if (!is.null(radius) && !is.null(buffer)) {
    if (all(radius == buffer)) {
      radius <- NULL
    } else {
      stop("Only one of radius or buffer can be provided, not both")
    }
  }
  if (!missing(radius) && !is.null(radius) && (missing(buffer) || is.null(buffer)) ) {
    buffer <- radius
    radius <- NULL
  }
  ############################################################## #
  # "https://httr2.r-lib.org/reference/req_body.html"
  baseurl <- paste0(baseurl, endpoint)
  req <- httr2::request(baseurl)
  ############################################################## #








  # . ####
  ############################################################## #

  # > data endpoint ####

  if (endpoint == "data") {

    ############### #
    ## . sites, shape, fips, buffer ####

    ## API defaults were:
    #  sites = NULL, shape = NULL, fips = NULL, geometries = FALSE, scale = NULL, buffer=0
    if (is.null(sites) && !is.null(lat) && !is.null(lon)) {
      sites <- data.frame(lat=lat,lon=lon)
    }
    if (sum(!is.null(shape), !is.null(fips), !is.null(sites), !is.null(zipcode)) != 1) {
      stop("Exactly one of shape, fips, sites (lat/lon), or zip/zipcode must be provided, and others must be missing or NULL")
    }
    if (!is.null(zipcode)) {sitetype <- "shp"}
    if (!is.null(shape)) {sitetype <- "shp"}
    if (!is.null(fips))  {sitetype <- "fips"}
    if (!is.null(sites)) {sitetype <- "latlon"}
    if ("" %in% shape) {shape <- NULL}
    if ("" %in% fips)  {fips  <- NULL}
    if ("" %in% sites) {sites <- NULL}

    # scale is used only with fips. No scale is assumed: without one, every fips
    # must be a blockgroup FIPS (returned as given, one row each), matching the
    # API's own rule (EJAM-API#66). Sending "blockgroup" for those gives the same
    # result and also works with an API version from before that rule.
    # scale "state", "city" or "tract" is checked here too, for the same reason.
    if (is.null(fips)) {
      scale <- NULL
    } else if (is.null(scale) || scale %in% c("state", "city", "tract")) {
      # These cases depend on the type of each fips.
      if (ejam_functions_available && exists("fipstype", mode = "function", inherits = TRUE)) {
        fips_types <- fipstype(fips, quiet = TRUE)
        # The API also accepts a name like "DE", so check what a name converts to.
        isname <- is.na(fips_types)
        if (any(isname) && exists("name2fips", mode = "function", inherits = TRUE)) {
          converted <- tryCatch(suppressWarnings(name2fips(fips[isname])), error = function(e) NULL)
          if (length(converted) == sum(isname)) {
            fips_types[isname] <- fipstype(converted, quiet = TRUE)
          }
        }
      } else {
        fips_types <- unname(c(`2` = "state", `5` = "county", `7` = "city", `11` = "tract", `12` = "blockgroup")[
          as.character(nchar(as.character(fips)))])
      }
      if (is.null(scale)) {
        if (length(fips_types) == 0 || !all(fips_types %in% "blockgroup")) {
          stop('scale must be specified unless every FIPS code is a blockgroup FIPS. Use scale = "blockgroup" for one row per blockgroup in the area, "county" for one row per county, or "state", "city" or "tract" for one row per FIPS code of that type.')
        }
        scale <- "blockgroup"
      } else if (length(fips_types) == 0 || !all(fips_types %in% scale)) {
        # "state", "city" and "tract" return each fips as given, so each must be that type
        stop(sprintf('scale = "%s" returns each FIPS code as given, so every FIPS code must be a %s FIPS. Use scale = "blockgroup" or "county" to split an area into smaller units.', scale, scale))
      }
    }

    # API default is buffer = 0
    # BUT for latlon case, radius = 3 is default in other EJAM functions, so use that here in that case, or API fails if you provide sites i.e., point(s), with buffer=0
    if (is.null(buffer)) {
      if (sitetype == "latlon") {
        buffer <- 3
      } else {
        buffer <- 0
      }
    }

    ############### #
    # . params as list ####

    params <- list(

      sites = sites,
      geometries = geometries,
      scale = scale,

      shape = shape,
      fips = fips,
      zipcode = zipcode,
      buffer = buffer
    )
    params <- c(params, ...)
    ## drop the ones that are NULL, actually, for this API
    params = params[!sapply(params, is.null)]

    if ("shape" %in% names(params)) {
      # API expects to get shape as GeoJSON format text, not "sf" class spatial data.frame
      params <- params[names(params) != "shape"]
      if (!("geojson" %in% class(shape))) {
        if ("sf" %in% class(shape)) {
          shape <- geojsonsf::sf_geojson(shape)
        } else {
          stop("shape or shapefile must be class sf or geojson")
        }}
      params <- c(params, shape = shape)
      # params <- c(params, shape = EJAM::shape2geojson(shape, combine_in_one_string = TRUE))

      ############### ################ #
      # >> table, via req_body_json() ####
      ############### ################ #

      req <- httr2::req_body_json(req = req, data = params)
      #  # see  https://httr2.r-lib.org/reference/req_body.html#ref-examples

    } else {
      req <- httr2::req_body_json(req = req, data = params)
    }
    if (dry_run) {
      ## . dry_run data request ####
      # cat("Parameters passed as data to req_body_json() are \n")
      # print(params)
      (httr2::req_dry_run(req = req))
      return(req)
    }
    response <- httr2::req_perform(req = req)

    dframe <- jsonlite::fromJSON(httr2::resp_body_string(resp = response))
    if (ejamit_format) {
      ejamitout <- list(results_bysite = data.table::data.table(dframe),
                        results_overall = data.table::data.table(dframe)[1, ],
                        sitetype = sitetype)
      if (!is.null(zipcode)) {
        ejamitout$site_method <- "ZIP"
        ejamitout$zipcode <- dframe$zipcode
      }
      return(ejamitout)
    } else {
      return(dframe)
    }

  } else {
    ############################################################## #

    # > report endpoint ####

    if (endpoint == "report") {
      if (!is.null(zipcode) && is.null(buffer)) buffer <- 0

      ## . lat, lon ####
      # for the report endpoint
      # the api allowed lat,lon,shape,fips,buffer (not sites)
      if (is.null(lat) && is.null(lon) && !is.null(sites)) {
        lat <- sites$lat; lon <- sites$lon
      }
      if (sum(!is.null(shape), !is.null(fips), (!is.null(lat) && !is.null(lon)), !is.null(zipcode)) != 1) {
        stop("Exactly one of shape, fips, sites (lat/lon), or zip/zipcode must be provided, and others must be missing or NULL")
      }
      ################################## #
      ### to create the URL for a report without using  EJAM::url_ejamapi() :
      # just needs functions in URL_API_NON_EJAM_FUNCTIONS.R

      latlon_length_mismatch <- !is.null(lat) && !is.null(lon) && length(lat) != length(lon)
      if (latlon_length_mismatch) {
        warning("lat and lon should have the same length for a multisite report")
      }
      # The API now supports multisite reports for endpoint='report': pass
      # sitenumber=0 (or "overall") via ... for an aggregate report over all sites.
      # Many/large polygons may exceed URL length for this GET-based path; for
      # those, use the API's POST /report endpoint.
      if (NROW(shape) > 1) {
        message("Multiple polygons in a GET report URL may exceed URL-length limits; ",
                "consider the API's POST /report endpoint for many/large polygons.")
      }

      # . params as list ####

      if (!ejam_functions_available) {

        # handle shape parameter - must be sf or geojson class if provided
        if (!is.null(shape)) {
          if ("sf" %in% class(shape)) {
            shape <- geojsonsf::sf_geojson(shape) # make it geojson string
          } else {
            if ("geojson" %in% class(shape)) {
              # ok now as geojson string
            } else {
              stop("shape or shapefile must be class sf or geojson")
            }
          }
        }
        params <- list(  # standalone version differed here
          lat = lat, lon = lon,
          shape = shape, # ok now as geojson string
          fips = fips,
          zip = if (!is.null(zipcode)) paste(zipcode, collapse = ",") else NULL,
          buffer = buffer,  # standalone version differed here
          fileextension = fileextension,
          sitenumber = dotz$sitenumber,
          version = version  # EJAM version tag so API can serve the matching data vintage
        )
        urlx <- url_from_keylist(baseurl = paste0( baseurl, "?"),  # standalone version differed here!
                                 keylist = params  # standalone version differed here
        )
        # standalone version differed here
        # standalone version differed here

        # req <- httr2::request(base_url = paste0( baseurl, "?"))
        # req <- httr2::req_body_json(req, params)

      } else {
        ################################## #
        # url_ejamapi() handles shape itself
        ############### #
        params <- list(
          baseurl = paste0( baseurl, "?"),
          lat = lat, lon = lon,
          # shapefile = shape, # EJAM::url_ejamapi() handles shape itself, and it would not work to pass "sf" class via ...
          fips = fips,
          radius = buffer
        )
        params <- c(params, ...)
        ############### #

        # . url_ejamapi()   ####

        urlx <- url_ejamapi(baseurl = paste0( baseurl, "?"),
                            lat = lat, lon = lon,
                            shapefile = shape, # EJAM::url_ejamapi() handles shape itself
                            fips = fips,
                            zipcode = zipcode,
                            radius = buffer, # default was 3 miles for points
                            fileextension = fileextension,
                            version = version,
                            ...
        )
      }

      if (dry_run) {
        ############### #
        ## . dry_run report request ####
        if (ejam_functions_available) {
          cat("Equivalent using EJAM::url_ejamapi() function:\n")
          print(call("url_ejamapi",
                     baseurl = paste0( baseurl, "?"),
                     lat = lat, lon = lon,
                     shapefile = shape, ###  change this - it prints too much to console in dry run
                     fips = fips,
                     radius = buffer,
                     fileextension = fileextension
                     ## and other params via ... not as simple to print here
          ))
          otherparams = rlang::list2(...)
          if (length(otherparams) > 0) {
            cat("but with these additional parameters: \n")
            dput(otherparams)
          }
        }
        cat("URL: ", urlx, "\n")
        return(urlx)
      }
      ############### #
      ############################################################## #

      ## . multiple reports ####

      # handle request for multiple reports ( or possibly 1 report on multiple places ) ***

      if (length(urlx) > maxreports) {
        urlx = urlx[1:maxreports]
        warning("returning only", maxreports, "reports, the current max here")
      }
      reports = list()
      for (i in seq_along(urlx)) {

        # The API now honors sitenumber (default 1; pass sitenumber=0 / "overall" via ... for a multisite report).
        # In url_ejamapi(), sitenumber 0 means overall combo report, -1 means N reports (one per site), 1 means just site #1.
        # Note a better way to get reports once EJAM is installed is ejam2report(ejamit()) directly.

        if (fileextension %in% "pdf") {

          ############### ################ #
          ## >> pdf, via download.file() ####
          ############### ################ #

          # download the .pdf file to a temp folder
          temp_file <- tempfile(fileext = ".pdf")
          download.file(url = urlx[i], destfile = temp_file)

          if (browse) {

            if (interactive()) {
              outcome = try(browseURL(temp_file), silent = FALSE)
              if (inherits(outcome, "try-error")) {
                warning("failed to view report file using browseURL() in ejamapi()")
              }
            } else {
              # show the pdf file if NOT interactive ?  check if this would work
              outcome = try(browseURL(temp_file), silent = TRUE)
              if (inherits(outcome, "try-error")) {
                warning("failed to view report file using browseURL() in ejamapi()")
              }
              # message("cannot use browse=TRUE for pdf reports currently in ejamapi() ")
            }

          }
          reports[[i]] <- as.vector(temp_file) # vector of paths, not list of html docs,  returning pdf files probably not feasible so could at least return paths

        } else {
          if (fileextension %in% "html") {

            ############### ################ #
            ## >> html, via req_perform() ####
            ############### ################ #

            if (save_and_return_html) {
              # download the html so it can be printed in viewer and
              # gets returned as HTML in a list, from this function
              req_i    <- httr2::request(urlx[i])
              response <- httr2::req_perform(req = req_i)
              html_report <- htmltools::HTML(httr2::resp_body_string(response))
              if (browse) {
                htmltools::html_print(html_report) # , viewer = browseURL) # browser will not work if it is enforcing https and not allowing http
              }
              reports[[i]] <- html_report
            } else {
              # simply open browser to show each report, without downloading or returning the HTML
              # just return the URL(s)
              if (browse) {
                browseURL(urlx[i])
              }
              reports[[i]] <- urlx[i]
            }

          } else {
            stop("fileextension must be 'pdf' or 'html'")
          }
        }
      }
      invisible(reports)
    } else {
      ############################################################## #
      if (endpoint == "query") {

        warning("The 'query' endpoint may not yet be fully implemented in ejamapi().")
        otherparams = rlang::list2(...)
        if (all(c("attribute", "value") %in% names(otherparams))) {
          if (length(otherparams$attribute) != 1 || length(otherparams$value) != 1) {
            stop("attribute and value parameters must each be length 1")
          } else {

            params <- otherparams[names(otherparams) %in% c('attribute', 'value')]
            req <- httr2::req_method(req, "POST")
            req <- httr2::req_url_query(req, attribute = params$attribute, value = params$value)

            if (dry_run) {
              ## . dry_run query  ####
              (httr2::req_dry_run(req = req))
              return(req)
            }
            response <- httr2::req_perform(req = req)
            if (httr2::resp_is_error(response)) {
              stop("API query endpoint responded with an error")
            }
            dframe <- jsonlite::fromJSON(httr2::resp_body_string(resp = response))
            return(dframe)
          }
        } else {
          stop('attribute and value parameters are required for the query endpoint')
        }


      } else {
        stop("endpoint must be 'report' or 'data' or 'query'")
      }
    }
  }
}
######################################################### #
