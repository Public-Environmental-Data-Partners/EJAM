
# SEVERAL FUNCTIONS ARE IN THIS FILE ####
#
# See source document outline for list of functions defined here ####

#  seealso mapfast() mapfastej() ejam2map()

########################### # ########################### # ########################### # ########################### #


############################ #

#' helper - map the merge of ejamit(shapefile = x) output and the shapefile x
#' @details used by server, [ejam2map()], and [mapfast()]
#' @param shp spatial data.frame
#' @param out output of ejamit()
#' @param radius_buffer optional but can be obtained from out
#' @param color optional
#' @param launch_browser set TRUE to have it launch browser to show map.
#' @param sitenumber_label optional, display-only override (a number or short text) of the
#'   site number shown in map popups, passed to [popup_from_ejscreen()].
#'   Only relevant when mapping a single site -- see [ejam2report()], whose
#'   sitenumber_label parameter this supports.
#' @param popup_style `"auto"`, `"full"`, `"short"`, or `"none"` (no popups). See [map_popup_style()].
#' @details Each polygon's layerId is the row number of that site in `out$results_bysite`,
#'   so the web app can build the popup for a shape when it is clicked.
#'   If there are more than `default_max_shapes_map_unsimplified` shapes, they are
#'   simplified for the map (see [map_shapes_simplified()]).
#'
#' @return map html widget
#'
#' @keywords internal
#'
map_ejam_plus_shp <- function(shp, out, radius_buffer = NULL, color = '#000080', launch_browser = FALSE,
                              sitenumber_label = NULL, # name-only, at end to avoid arg shift
                              popup_style = "auto"
                              ) {

  ## to use it in shiny app:
  # shp <- data_uploaded()  # reactive in shiny app already has ejam_uniq_id but outside shiny shp might lack that
  # out <- data_processed() # results of ejamit-like analysis, with ejam_uniq_id assigned before invalid rows were dropped
  # radius_buffer <- sanitized_radius_now()
  # mymap <- map_ejam_plus_shp(out = out, shp = shp, radius_buffer = radius_buffer)
  ### see also ejam2map()
  ### add popups parameter maybe

  if (!("results_bysite" %in% names(out))) {
    # maybe were given the table not the whole list
    if ("ejam_uniq_id" %in% names(out)) {
      # yes
      out <- list(results_bysite = out) # make it look like the full list from ejamit()
    } else {
      stop("out needs to be a list with results_bysite in it, as from ejamit()")
    }
  }
  if ("sitetype" %in% names(out)) {
    sitetype <- out$sitetype
  } else {
    sitetype <- ejamit_sitetype_from_output(out)
  }
  # Validate that shp is a spatial data.frame (sf object) or at least has a geometry column
  if (is.null(shp)) {
    stop("map_ejam_plus_shp() received invalid shp input: shp is NULL")
  }
  if ("ejam_uniq_id" %in% names(shp)) {
    # Assume we are in server, or at least assume that invalids were dropped after id assigned
    # If this function is used in the middle of server, is dealing with shp that already had ejam_uniq_id assigned after which invalids dropped.
  } else {
    if (NROW(shp) == 1 && NROW(out$results_bysite) == 1) {
      shp$ejam_uniq_id <- out$results_bysite$ejam_uniq_id
      # can just use cbind, not merge - sitenumber already limited each to 1 row, or was only 1 analyzed ever.
      #  if sitenumber was used, shapefile_from_any(cleanit=T) would assign ejam_uniq_id of 1, which probably no longer matches the one in out$results_bysite
    }  else {
      # If this function is used outside shiny, shp probably does not have ejam_uniq_id assigned and can have invalid rows
      # Should clean shp like ejamit() would do...
      # i.e. give it NEW ejam_uniq_id 1:NROW and then doesn't matter if we drop invalid or empty here since
      # that happens next based on the valid flag out$results_bysite$valid, merged on ejam_uniq_id
      # This just adds id, may change crs, and
      #  drops polygons if not valid, but may leave empty. see shapefile_clean()
      # numbers them before dropping invalid ones
      shp <- shapefile_from_any(shp, cleanit = TRUE, silentinteractive=TRUE) # this might not be exactly what happens in server or ejamit?    # returns NULL if none valid
    }
  }
  if (!inherits(shp, "sf") && !("geometry" %in% names(shp))) {
    stop("map_ejam_plus_shp() received invalid shp: expected an sf spatial data.frame with a geometry column")
  }
  shp <- shp[, c("ejam_uniq_id", "geometry")] # the "valid" column is in out$results_bysite, not in shp, and shp should have even invalid rows.
  # If color is one color per row of out$results_bysite, it has to travel with those rows,
  # since merge() can reorder them and invalid or empty polygons get dropped below.
  color_by_row <- length(color) > 1 && length(color) == NROW(out$results_bysite)
  if (color_by_row) {
    out$results_bysite$ejam_map_color <- color
  }
  # in FIPS case, ejam_uniq_id is fips not 1:N, so merge() here would fail.
  # but if we assume same NROW and same sort for shp and out#results_bysite, then we can just use the row number to match them up, or use cbind(shp, out$results_bysite)
  if (sitetype %in% "fips") {
    shp$ejam_uniq_id <- NULL # since it is 1:NROW there but was the fips value in out$results_bysite
    shpout <- cbind(shp, out$results_bysite) # retains "sf" class only if shp is 1st in cbind()
    names(shpout)[names(shpout) != "geometry"] <- names(out$results_bysite) #  fixes colnames where dot replaced space
    # headers2fix = sapply(global_or_param("default_reports"), function(x) x$header)
  } else {
    if (NROW(shp) == 1 && NROW(out$results_bysite) == 1) {
      shpout <- cbind(shp[,"geometry"], out$results_bysite) # retains "sf" class only if shp is 1st in cbind()
      names(shpout)[names(shpout) != "geometry"] <- names(out$results_bysite) #  fixes colnames where dot replaced space
    } else {
      # must ensure merge does not mess up spatial data.frame. cbind(shp, df) is fine.
      shpout <- merge(shp, out$results_bysite,
                      by = "ejam_uniq_id",
                      all.x = FALSE, all.y = TRUE)
    }
  }
  # as long as inputs are correct, matching on id should work and then we can drop invalid polygons to avoid mapping them.
  # and all.x or all.y should not matter
  # but we are about to drop all invalid ones to avoid mapping them.
  if (!("valid" %in% names(shpout))) {
    shpout$valid <- TRUE
  }
  # drop empty geometry rows
  shpout$valid <- shpout$valid & !(sf::st_is_empty(shpout))
  if (sum(!shpout$valid, na.rm = TRUE) > 0 ) {
    message("There were ", sum(!shpout$valid, na.rm = TRUE), " invalid polygons." )
  }
  shpout <- shpout[shpout$valid, ] # Drop invalid polygons, dont try to map
  if (color_by_row) {
    color <- shpout$ejam_map_color # now only the colors of the polygons being mapped
    shpout$ejam_map_color <- NULL
  }

  if (NROW(shpout) == 0) {
    mymap <- leaflet::leaflet(width = if (isTRUE(getOption("shiny.testmode"))) 1000 else NULL) %>%
      leaflet::addTiles() %>%
      leaflet::fitBounds(-115, 37, -65, 48)
  } else {
    # row number of each site in out$results_bysite, as layerId, so the web app can build a popup on click
    layer_ids <- match(shpout$ejam_uniq_id, out$results_bysite$ejam_uniq_id)
    popup_style <- map_popup_style(NROW(shpout), popup_style)
    if (popup_style == "none") {
      pops <- NULL
    } else {
      # linkcolnames = sapply(global_or_param("default_reports"), function(x) x$header)
      pops <- popup_from_ejscreen(
        shpout %>% sf::st_drop_geometry(),
        sitenumber_label = sitenumber_label,
        sitenumbers = layer_ids, # the site's row in results_bysite, not 1,2,3 of the valid ones (issue #801)
        detailed = (popup_style == "full")
      )
    }
    shpout <- map_shapes_simplified(shpout) # only if there are many
    if (is.null(radius_buffer)) {
      radius_buffer <- out$results_bysite$radius.miles[1]
    }
    if (!is.na(radius_buffer) && radius_buffer > 0) {
      shpout <- sf::st_buffer(shpout, # was "ESRI:102005" but want 4269
                              dist = units::set_units(radius_buffer, "mi"))
    } else {
      ## why was it doing this ?
      shpout <- shpout %>%
        sf::st_zm() %>% sf::as_Spatial()
    }

    mymap <- leaflet::leaflet(shpout, width = if (isTRUE(getOption("shiny.testmode"))) 1000 else NULL) %>%
      leaflet::addTiles()  %>%
      leaflet::addPolygons(color = color,
                           popup = pops,
                           layerId = layer_ids,
                           popupOptions = leaflet::popupOptions(maxHeight = 200))
  }

  # see in browser ### #

  if (launch_browser && !shiny::isRunning()) {
    # map2browser() would do the same
    fname <- tempfile("map_", fileext = ".html")
    htmlwidgets::saveWidget(mymap, file = fname)
    fname <- normalizePath(fname) # helps it work on MacOS
    # htmltools::save_html  # *** might work also?
    browseURL(fname)
    cat(fname, "\n")
  }

  return(mymap)
}
########################### # ########################### # ########################### # ########################### #


#' Map - points - Update leaflet map of points, in shiny app
#'
#' @description update a leaflet map within the EJAM shiny app with uploaded points such as facilities
#' @param mymap, leafletProxy map object to be added to
#' @param rad, a size for drawing each circle (buffer search radius)
#' @param highlight, a logical for whether to highlight overlapping points (defaults to FALSE)
#' @param clustered, a vector of T/F values for each point, indicating if they overlap with another
#' @param popup_vec, a vector of popup values to display when points are clicked. Length should match number of rows in the dataset.
#' @param use_marker_clusters, boolean for whether to group points into markerClusters. The shiny app sets it TRUE when there are more points than default_max_pts_map_show_unclustered (see [map_size_setting()]).
#' @return a leaflet map with circles, circleMarkers, and basic popup
#'
#' @keywords internal
#'
map_facilities_proxy <- function(mymap, rad = 3, highlight = FALSE, clustered = FALSE,
                                 popup_vec = NULL, use_marker_clusters = FALSE) {

  ## map settings
  base_color      <- '#000080'
  cluster_color   <- 'red'
  circleweight <- 4

  ## if checkbox to highlight clusters is checked
  if (highlight) {
    ## compare latlons using is_clustered() reactive
    circle_color <- ifelse(clustered, cluster_color, base_color)
  } else {
    circle_color <- base_color
  }

  if (!use_marker_clusters) {
    ## add to leafletProxy call from Shiny app
    mymap <- mymap %>%
      leaflet::clearShapes() %>%
      leaflet::addCircles(
        radius = rad * meters_per_mile,
        color = circle_color, fillColor = circle_color,
        fill = TRUE, weight = circleweight,
        group = 'circles',
        popup = popup_vec
      ) %>%
      leaflet.extras::addFullscreenControl()
  } else {
    ## add to leafletProxy call from Shiny app
    mymap <- mymap %>%
      leaflet::clearShapes() %>%
      leaflet::clearMarkerClusters() %>%
      leaflet::addCircles(
        radius = rad * meters_per_mile,
        color = circle_color, fillColor = circle_color,
        fill = TRUE, weight = circleweight,
        group = 'circles',
        popup = popup_vec
      ) %>%
      leaflet::addCircleMarkers(
        radius = 0,
        color = circle_color, fillColor = circle_color,
        fill = TRUE, weight = circleweight,
        clusterOptions = leaflet::markerClusterOptions(),
        popup = popup_vec
      ) %>%
      leaflet::groupOptions(group = 'markers', zoomLevels = 1:6) %>%
      leaflet::groupOptions(group = 'circles', zoomLevels = 7:20) %>%
      leaflet.extras::addFullscreenControl()
  }
  ## return map
  mymap
}
########################### # ########################### # ########################### # ########################### #


#' Basic map of county outlines within specified state(s)
#' Not used by shiny app
#' @param ST a vector of one or more state abbreviations, like
#'
#'   ST = "ME"  or  ST = c("de", "RI"), or
#'
#'   \code{ST = fips2stateabbrev(fips_state_from_statename(c("Rhode Island", "district of columbia")))}
#'
#'   or e.g., all counties in EPA Region 1:
#'
#'   \code{ST = stateinfo$ST[stateinfo$REGION == 1]}
#'
#' @param colorcolumn name of column to use in setting colors of counties on map,
#'   but must be one returned by [shapes_counties_from_countyfips()] like "STATE_NAME"
#' @param type must be "leaflet" or can be "mapview" if installed and loaded
#' @examples
#' \donttest{
#' map_counties_in_state(ST = c('id', 'mt'))
#' map_counties_in_state(ST = c('id', 'mt'),
#'   colorcolumn = "STATE_NAME")
#'
#' map_counties_in_state(ST = c('id', 'mt'), type = "mapview")
#' map_counties_in_state(ST = c('id', 'mt'), type = "mapview",
#'   colorcolumn = "STATE_NAME")
#'
#'  map_counties_in_state(
#'   ST = c( 'md', 'pa'),
#'    type = "mapview", colorcolumn = "POP_SQMI")
#' }
#' @return a map
#'
#' @export
#'
map_counties_in_state <- function(ST = "DE", colorcolumn = c('pop', "NAME", "POP_SQMI", "STATE_NAME")[1],
                                  type = c("leaflet", "mapview")[1]) {

  cshapes <- shapes_counties_from_countyfips(fips_counties_from_state_abbrev(ST))

  cshapes$area_sqmi <- round(area_sqmi(shp = cshapes), 0)

  countypops <- blockgroupstats[substr(bgfips, 1, 5) %in% cshapes$FIPS,
                                .(countypop = sum(pop, na.rm = T)),
                                by = .(countyfips = substr(bgfips, 1, 5))]
  cshapes$pop <- countypops$countypop[match(cshapes$FIPS, countypops$countyfips)]
  cshapes$CountyPopulation <- prettyNum(cshapes$pop, big.mark = ",")

  if (is.null(colorcolumn) || !(colorcolumn %in% names(cshapes))) {
    if ("pop" %in% names(cshapes)) {
      colorcolumn <- "pop"
    } else {
      colorcolumn <- names(cshapes)[1]
    }}
  colorscore = as.vector(unlist(sf::st_drop_geometry(cshapes[, colorcolumn])))

  if (type == "leaflet") {

    if (length(unique(colorscore)) > 10 && is.numeric(colorscore)) {
      # continuous ramp of map colors
      vpal <- leaflet::colorNumeric("viridis", domain = NULL)
      x = map_shapes_leaflet(cshapes,
                             color = ~vpal(colorscore))
    } else {
      # bins of map color
      vpal <- leaflet::colorFactor('viridis', domain = NULL)
      x = map_shapes_leaflet(cshapes,
                             color = ~vpal(factor(colorscore))  ) }
  }
  if (type == "mapview") {
    if (length(unique(colorscore))  > 10 && !is.numeric(colorscore)) {
      x = map_shapes_mapview(cshapes,
                             zcol = colorcolumn, legend = FALSE,
                             col.regions = mapview::mapviewGetOption("raster.palette"))
      # col.regions = colorscore

    } else {
      x = map_shapes_mapview(cshapes,
                             zcol = colorcolumn, legend = TRUE
                             , col.regions = mapview::mapviewGetOption("raster.palette"))
      #col.regions = colorscore)
    }
  }
  # print(x)
  return(x)
}
########################### # ########################### # ########################### # ########################### #


#' Map - County polygons / boundaries - Create leaflet or static map of results of analysis
#'
#' @param mydf something like  ejamit(fips = fips_counties_from_statename("Kentucky"), radius = 0)$results_bysite
#' @param ST ignored if mydf is provided. If mydf is omitted, ST can be the 2-character
#'   abbreviation of a State, and the function will run the analysis of all counties in that state before drawing the map.
#' @param colorvarname colname of indicator in mydf that drives color-coding
#'   (or alternatively, colorvarname = "green" means a single specific color for all, like "green")
#' @param static_not_leaflet set TRUE to use [map_shapes_plot()] instead of [map_shapes_leaflet()]
#' @param main title for map
#' @param colorfills Vector of colors shown in the legend. The historical
#'   default is darkgray, yellow, orange, and darkred. Set this to the same
#'   colors as colorpalette to match the polygon fills exactly.
#'   (For a column that is not a percentile, the legend already uses the
#'   colors of colorpalette if these are left at their defaults -- see details.)
#' @param colorlabels Vector of text labels shown in the legend, one per bin.
#' @param colorbins Increasing bin boundaries INCLUDING endpoints; the default
#'   is c(0, 80, 90, 95, 100). A cutoff belongs to the higher bin, and 100 is
#'   included in the last bin. A single number requests Leaflet's bin-count mode.
#' @param colorpalette Palette for filling polygons, default gray, yellow,
#'   orange, and red from [ejscreen_color_defaults()].
#' @param fillOpacity passed to [map_shapes_leaflet()] which passes it to [leaflet::addPolygons()]
#' @param ... depending on value of static_not_leaflet T/F, passed to [map_shapes_plot()]
#' or to [map_shapes_leaflet()] which passes it to [leaflet::addPolygons()], such as opacity=1
#'
#' @details This assumes that mydf$ejam_uniq_id contains county FIPS codes.
#'
#' Rows of mydf that are invalid sites, such as an invalid FIPS code, are not
#'   mapped. Each county that is mapped keeps its own color and popup.
#'
#' If colorvarname is a numeric column that is not a percentile (and colorbins,
#'   colorfills, colorlabels and colorpalette are left at their defaults),
#'   the same 4 colors are used with cutoffs at the 80th, 90th and 95th
#'   percentiles of the values of the counties that are mapped. The legend
#'   shows those cutoffs, in the same colors as the counties (colorpalette).
#'
#' For standard percentile columns produced by [ejamit()], a county's
#'   aggregated indicator score is compared with the blockgroup distribution
#'   in the US or its State, depending on colorvarname. A county shown at the
#'   90th percentile has an aggregated score at approximately the 90th
#'   percentile of that blockgroup distribution. It is not ranked against
#'   other counties, and this is not the average of its blockgroup percentiles.
#'
#' @seealso [mapfastej()] [map_shapes_leaflet()]
#' @return leaflet html widget (but if static_not_leaflet = TRUE,
#'   returns just shapes_from_fips(mydf$ejam_uniq_id), which has one row per
#'   row of mydf, with an empty shape for an invalid site).
#'   Returns NULL, with a warning, if there is nothing to map.
#' @examples \dontrun{
#' myfips = fips_counties_from_state_abbrev(c("AL", "GA", "MS"))
#' mydf = ejamit(fips = myfips )$results_bysite
#' mapfastej_counties(mydf, colorvarname = "pctile.pctnhba")
#' # Analyze and map all counties in one state without supplying mydf.
#' mapfastej_counties(ST = "DE", colorvarname = "state.pctile.o3")
#' # Keep the legend colors identical to the polygon palette.
#' colors <- EJAM:::ejscreen_color_defaults()$colorfills
#' mapfastej_counties(mydf, colorpalette = colors, colorfills = colors)
#'  }
#'
#' @export
#'
mapfastej_counties <- function(mydf, colorvarname = "pctile.Demog.Index.Supp",
                               colorfills = c('darkgray', 'yellow', 'orange', 'darkred'),
                               colorlabels = ejscreen_color_defaults()$colorlabels,
                               colorbins = c(0, ejscreen_color_defaults()$colorbins, 100),
                               colorpalette = ejscreen_color_defaults()$colorfills,
                               static_not_leaflet = FALSE, main = "Selected Counties",
                               fillOpacity = 0.5,
                               ST = "DE",
                               ...) {

  if (missing(mydf)) {
    # Data not provided, so if they specified 1 State, run analysis to get data.
    stopifnot(!is.null(ST), length(ST) == 1, ST %in% stateinfo$ST)
    fips <- fips_counties_from_state_abbrev(ST)
    out <- ejamit(fips = fips, radius = 0)
    mydf <- out$results_bysite
    rm(out)
  }
  bin_by_quantile <- FALSE # TRUE only if colorvarname is a column that is not a percentile
  na_color <- "#808080"    # fill for a county with no score

  # *** CANNOT HANDLE colorvarname = ANYTHING ELSE BESIDES THOSE SCALED 0 TO 100, SO FAR
  if (!(colorvarname %in% names(mydf))) {
    if ( (colorvarname[1] %in% colors()) || substr(colorvarname[1], 1, 1) == "#") {
      # try to interpret colorvarname as a single R color name like "red" or as hex code of color
      if (length(colorvarname) != 1) {
        warning('using only first colorvarname')
        colorvarname = colorvarname[1]
      }
      colorfills <- colorvarname
      colorlabels <- "CountyMap"
      colorbins <- 100
      colorpalette <- rep(colorvarname, 2)
      mydf$countymap <- 100 # colorvarname
      colorvarname <- 'countymap'
    } else {
      warning('Selected value for "colorvarname" not found. Please try a different indicator.')
      return(NULL)
    }
  } else {
    if (missing(colorfills) && missing(colorlabels) && missing(colorbins) && missing(colorpalette)) {
      if (!grepl('pctile', colorvarname)) {
        # It is not one of the standard percentile variables, so it might not vary 0:100 as the defaults assume.
        # The same 4 colors are used, with cutoffs worked out below, once it is known which rows are mapped.
        if (!is.numeric(mydf[[colorvarname]])) {
          stop("colorvarname must be the name of a numeric column of mydf, but '", colorvarname, "' is not numeric")
        }
        bin_by_quantile <- TRUE
      }
    }
  }

  # mydf has one row per site, including invalid sites, so get one shape per row:
  # shapes_from_fips() returns an empty shape for a FIPS that is invalid or missing, and
  # map_shapes_leaflet() drops each empty shape together with its popup and its color.
  # (shapes_counties_from_countyfips() returns only the valid ones, so colors and popups
  # were put on the wrong counties if any row was invalid - issue #801.)
  ids <- mydf$ejam_uniq_id
  suppressWarnings({
    idtype <- fipstype(ids)
    idtype[!fips_valid(ids)] <- NA
  })
  if (any(!is.na(idtype) & !(idtype %in% "county"))) {
    stop("mapfastej_counties() expects mydf$ejam_uniq_id to be county FIPS codes")
  }
  mymapdata <- shapes_from_fips(ids)
  if (is.null(mymapdata) || NROW(mymapdata) != NROW(mydf)) {
    warning("Could not get one boundary per row of mydf, so no map was drawn")
    return(NULL)
  }
  if (inherits(mymapdata, "sf")) {
    has_shape <- !(sf::st_is_empty(mymapdata) %in% TRUE)
    if (!any(has_shape)) {
      warning("No valid county FIPS codes with boundaries were found in mydf$ejam_uniq_id, so no map was drawn")
      return(NULL)
    }
    if (any(!has_shape)) {
      message(sum(!has_shape), " of ", length(has_shape),
              " rows are not mapped (invalid site or no boundary found)")
    }
  } else {
    has_shape <- rep(TRUE, NROW(mymapdata))
  }

  setDT(mydf)
  ## see color-coding of one percentile variable:
  scores <- as.vector(unlist(mydf[ , ..colorvarname]))
  if (bin_by_quantile) {
    # A column that is not a percentile: cutoffs at the 80th, 90th and 95th percentiles of the values of
    # the counties that are mapped (not of all places in some larger universe). A row that is not mapped
    # is left out, so that it cannot move the cutoffs of the counties that are shown.
    scores[!has_shape | !is.finite(scores)] <- NA
    probs <- c(0.80, 0.90, 0.95)
    colorbins <- c(0.5, 1.5, 2.5, 3.5, 4.5) # boundaries around bin numbers 1-4
    if (any(!is.na(scores))) {
      cuts <- as.vector(stats::quantile(scores, probs = probs, na.rm = TRUE))
      # Bin numbers 1-4, so the 4 colors and 4 legend labels match. A cutoff belongs to the higher bin.
      scores <- findInterval(scores, cuts) + 1L
      # The legend shows exactly the colors that fill the counties.
      colorfills <- pctile2colorhex(1:4, colorbins = colorbins, colorfills = colorpalette, na.color = na_color)
      colorlabels <- c(
        paste0("< ", round(cuts[1], 2), " (below ", 100 * probs[1], "%ile of these)"),
        paste0(round(cuts, 2), "+ (", 100 * probs, "%ile of these)")
      )
    } else {
      # no county that is mapped has a score, so there are no cutoffs to show
      scores <- rep(NA_integer_, length(scores))
      colorfills <- na_color
      colorlabels <- "No data"
    }
  }
  if (length(colorbins) >= 2L) {
    shading <- pctile2colorhex(scores, colorbins = colorbins,
                               colorfills = colorpalette, na.color = na_color)
  } else {
    # Retain Leaflet's numeric bin-count mode, including single-color maps.
    pal <- leaflet::colorBin(palette = colorpalette, domain = NULL, bins = colorbins)
    shading <- pal(scores)
  }

  if (static_not_leaflet) {

    # empty shapes (invalid sites) are not drawn, and each color stays with its own shape
    map_shapes_plot(mymapdata[has_shape, ], main = main, ...)
    plot(sf::st_geometry(mymapdata)[has_shape], col = shading[has_shape], add = TRUE)
    # to color code and flag the max value county:
    # flagged <- which.max(df[ , ..colorvarname])
    # plot(mymapdata[flagged, ], col = "purple", add = TRUE)
    mymap <- mymapdata # if ggplot, youd return the plot object but with plot() you cannot I think do that
    legend("topright",
           fill = colorfills,
           legend = colorlabels,
           title = fixcolnames(colorvarname, 'rname', 'shortlabel'))

  } else {

    myindicators <- c(colorvarname, names_d_ratio_to_state_avg, names_d_subgroups_ratio_to_state_avg)
    myindicators <- c(names(mydf)[1:9], myindicators)
    popindicators <- mydf[ , ..myindicators]
    popindicators <- table_round(popindicators) # decimal places set
    countynames <- fips2countyname(mydf$ejam_uniq_id)
    popindicators <- cbind(County = countynames, popindicators)
    poplabels <- fixcolnames(names(popindicators), 'r', 'shortlabel') # shorter, plain-English labels for indicators
    popup2 <- popup_from_any(popindicators, labels = poplabels)

    mymap <- map_shapes_leaflet(mymapdata, popup = popup2,
                                color = shading, fillOpacity = fillOpacity, ...)
    mymap <- mymap %>% leaflet::addLegend(
      colors = colorfills,
      labels = colorlabels,
      title = fixcolnames(colorvarname, 'rname', 'shortlabel'))
  }
  return(mymap)
}
########################### # ########################### # ########################### # ########################### #


#' Map - Blockgroup polygons / boundaries near 1 site - Create leaflet map
#'
#' Overlay blockgroups near 1 site, after plot_blocks_nearby(returnmap = TRUE)
#' @details Uses cached full-detail TIGER/Line blockgroup boundaries for the
#'   package's ACS vintage. Generalized cartographic boundaries are faster to
#'   draw but can move edges relative to the displayed block points, so this
#'   overlay explicitly retains detail.
#'
#' @param y  output of [plot_blocks_nearby()] but with returnmap = TRUE
#'
#' @return leaflet map widget
#' @seealso [plot_blocks_nearby()]  [map_shapes_mapview()]  [map_shapes_leaflet()]  [map_shapes_plot()]
#' @examples
#'  y <- plot_blocks_nearby(testpoints_10[5,],
#'         radius = 3,
#'         returnmap = TRUE)
#'  map_blockgroups_over_blocks(y)
#'
#' @export
#'
map_blockgroups_over_blocks <- function(y) {

  # y is output of plot_blocks_nearby(returnmap = TRUE)
  if ("leaflet" %in% class(y)) {
    # This is to extract bgids from the output of the leaflet htmlwidget map object y,
    #   as from  y = plot_blocks_nearby(testpoints_10[1,], returnmap = TRUE)
    bgids <-  unique(as.vector(sapply( y$x$calls[[2]]$args[[7]], function(z)   gsub(   ".*bgid: ([0-9]*)<.*", "\\1", z))))
  } else {
    # can we still work with y if it was created with returnmap = FALSE ?
    # bgids <- unique(y$bgid)
    stop('y must be output of something like plot_blocks_nearby(testpoints_10[1,], returnmap = TRUE)')
  }

  if (!exists("bgid2fips_arrow")) {
    dataload_dynamic("bgid2fips", return_data_table = FALSE)
  }
  bgid_lookup <- bgid2fips_arrow |>
    dplyr::select("bgid", "bgfips") |>
    dplyr::collect()

  bgfips <- bgid_lookup$bgfips[as.character(bgid_lookup$bgid) %in% bgids]

  # Retain detailed edges when overlaying Census block points; state caching
  # avoids repeated queries without simplifying the boundaries.
  x <- shapes_from_fips(bgfips, myservice_blockgroup = "tiger", year = acs_endyear())
  # add those FIPS shapes to the leaflet htmlwidget map
  mymap <-   y %>%
    leaflet::addGeoJSON(geojsonio::geojson_json(x), color = "green", group = "Blockgroups", data = x) %>%
    leaflet::addLayersControl(overlayGroups = "Blockgroups")
  cat("Turn off the blockgroup boundaries layer using the map layer control button, to enable popup info for each block point.\n")
  return(mymap)
}
########################### # ########################### # ########################### # ########################### #


#' Map - polygons - Use base R plot() to map polygons
#'
#' @param shapes like from shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE"))
#' @param main title for map
#' @param ... passed to plot()
#'
#' @return Just draws map using plot()
#'
#'
map_shapes_plot <- function(shapes, main = "Selected Census Units", ...) {

  plot(sf::st_combine(shapes), main = main, ...)
}
########################### # ########################### # ########################### # ########################### #


#' Map - polygons - Create leaflet map from shapefile, in shiny app
#'
#' @param shapes like from shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE")),
#'   or at least a data.frame that can be interpreted as indicating points via [shapefile_from_sitepoints()]
#' @param color passed to [leaflet::addPolygons()]
#' @param popup  passed to [leaflet::addPolygons()]
#' @param fillOpacity passed to [leaflet::addPolygons()]
#' @param ... passed to [leaflet::addPolygons()], such as opacity=1
#' @param popup_style used only if `popup` is NULL: `"auto"`, `"full"`, `"short"`, or `"none"`
#'   (no popups). See [map_popup_style()].
#' @details Each polygon's layerId is its row number in `shapes`, so the web app can build
#'   the popup for a shape when it is clicked. If there are more than
#'   `default_max_shapes_map_unsimplified` shapes, they are simplified for the map
#'   (see [map_shapes_simplified()]).
#' @return html widget from leaflet::leaflet()
#' @examples
#' out = testoutput_ejamit_10pts_1miles
#' out$results_bysite = out$results_bysite[1:2,]
#' map_shapes_leaflet(
#'   ejam2shapefile(out, save = FALSE),
#'   popup = popup_from_ejscreen(out$results_bysite)
#' )
#'
#' @export
#'
map_shapes_leaflet <- function(shapes, color = "green", popup = NULL, fillOpacity = 0.5, ..., popup_style = "auto") {

  # check if spatial class
  if (!inherits(shapes, "sf")) {
    # maybe it is just points? no radius available
    shapes <- try(shapefile_from_sitepoints(shapes), silent = TRUE)
    if (inherits(shapes, "try-error")) {
      warning("shapes must be a simple features object (sf) or data.frame of points")
      return(NULL)
    } else {
      # points but without area, radius
      shapes$area_sqmi <- 0
    }
  } else {
    if("SQMI" %in% colnames(shapes)) {
      shapes$area_sqmi <- round(shapes$SQMI, 1)
    } else {
      shapes$area_sqmi <- round(area_sqmi_from_shp(shapes), 1)
    }
  }

  # row numbers before empty geometries are dropped, to use as layerId
  layer_ids <- seq_len(NROW(shapes))

  ## DROP EMPTY GEOMETRIES ####
  empty <- try(sf::st_is_empty(shapes))
  if (!inherits(empty, "try-error")) {
    keep <- !empty
    keep[is.na(keep)] <- FALSE  # treat NA-geometry rows (missing boundary) as empty
    if (!is.null(popup) && length(popup) == length(keep)) {
      popup_keep <- try(popup[keep], silent = TRUE)
      if (!inherits(popup_keep, "try-error")) {
        popup <- popup_keep
      }
    }
    # one color per row must lose the same rows, or later shapes get the wrong colors
    if (length(color) > 1 && length(color) == length(keep)) {
      color <- color[keep]
    }
    shapes = shapes[keep, ]
    layer_ids <- layer_ids[keep]
  }

  if ("FIPS" %in% names(shapes) && !("pop" %in% names(shapes))) {
    # if it already has "pop" then dont bother with this sometimes slow way of getting pop counts:
    shapes$Population_ACS <- fips2pop(shapes$FIPS)
  }

  popup_style <- map_popup_style(NROW(shapes), popup_style)
  if (is.null(popup) && popup_style != "none") {
    # if all but 3 colnames are in both, looks like results of ejamit(), so use that type of popup formatting
    if (length(setdiff2(names(shapes), names(testoutput_ejamit_10pts_1miles$results_overall))) < 3) {
      popup = popup_from_ejscreen(sf::st_drop_geometry(shapes), # linkcolnames = sapply(global_or_param("default_reports"), function(x) x$header)
                                  detailed = (popup_style == "full"))
    } else {
      # Some columns (e.g. "EJAM Report", "EJScreen Map") hold EJAM-generated <a href>
      # links, so escaping them would show raw markup like "&lt;a href=..." in the
      # popup. popup_from_df_with_urls() skips escaping for ONLY those named columns
      # and still escapes everything else, so arbitrary/user-supplied columns stay
      # protected (the XSS fix in e28936dd).
      popdf <- sf::st_drop_geometry(shapes)
      linkcols <- intersect(
        names(popdf),
        as.character(sapply(global_or_param("default_reports"), function(z) z$header))
      )
      if (length(linkcols) > 0) {
        popup <- popup_from_df_with_urls(popdf, column_names_urls = linkcols)
      } else {
        popup <- popup_from_any(popdf)
      }
    }
  }

  shapes <- map_shapes_simplified(shapes) # only if there are many

  mymap <- leaflet::leaflet(shapes) %>%
    leaflet::addPolygons(color = color, fillOpacity = fillOpacity,
                         popup = popup, popupOptions = leaflet::popupOptions(maxHeight = 200),
                         layerId = layer_ids,
                         ...) %>%
    leaflet::addTiles()
  return(mymap)
}
########################### # ########################### # ########################### # ########################### #

#' Map - polygons - Update leaflet map by adding shapefile data, in shiny app
#'
#' @param mymap map like from leafletProxy()
#' @param shapes like from shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE"))
#' @param color passed to leaflet::addPolygons()
#' @param popup passed to leaflet::addPolygons()
#'
#' @return html widget like from leaflet::leafletProxy()
#'
#' @export
#' @keywords internal
#'
map_shapes_leaflet_proxy <- function(mymap, shapes, color = "green", popup = shapes$NAME)  {
  # *** need to confirm this default for popup is right -
  # compare to the one now in map_shapes_leaflet()
  # in RStudio console, can do  map_shapes_leaflet(shapes)

  ## DROP EMPTY GEOMETRIES ####
  # Filter popup in sync with shapes so they stay positionally aligned (issue #267)
  empty <- try(sf::st_is_empty(shapes))
  if (!inherits(empty, "try-error")) {
    keep <- !empty
    keep[is.na(keep)] <- FALSE  # treat NA-geometry rows (missing boundary) as empty
    if (!is.null(popup) && length(popup) == length(keep)) {
      popup_keep <- try(popup[keep], silent = TRUE)
      if (!inherits(popup_keep, "try-error")) {
        popup <- popup_keep
      }
    }
    # one color per row must lose the same rows, or later shapes get the wrong colors
    if (length(color) > 1 && length(color) == length(keep)) {
      color <- color[keep]
    }
    shapes = shapes[keep, ]
  }
  mymap <- mymap %>%
    leaflet::addPolygons(data = shapes, color = color,  popup = popup, popupOptions = leaflet::popupOptions(maxHeight = 200)) %>%
    leaflet::addTiles()
  return(mymap)
}
########################### # ########################### # ########################### # ########################### #

## helpers for leaflet maps ####

########################## ########################### #

# see examples below

map_add_shp = function(map = leaflet::leaflet(), shp, group="polygons", layerId = "polygons", ...) {
  # x = geojsonio::geojson_json(shp)
  # x = geojsonio::geojson_list(shp)
  leaflet::addGeoJSON(map = map, group = group, layerId = layerId,
                      geojson = geojsonio::geojson_json(shp),
                      ...) %>%
    leaflet::addLayersControl(overlayGroups = group)
}
########################## ########################### #
map_add_pts = function(map = leaflet::leaflet(), sitepoints,
                       group="points", layerId = "points", ...) {

  leaflet::addCircles(map = map, group = group, layerId = layerId,
                      lng = sitepoints$lon,
                      lat = sitepoints$lat,
                      ...) %>%
    leaflet::addLayersControl(overlayGroups = group)
}
########################## ########################### #
map_add_bbox = function(map = leaflet::leaflet(), bb, group="boundingbox", layerId = "boundingbox", ...) {
  # bb = shapefile2bboxdf(testinput_shapes_2[1, ])
  leaflet::addRectangles(map = map, group = group, layerId = layerId,
                         lng1 = bb$xmin, lat1 = bb$ymin,
                         lng2 = bb$xmax, lat2 = bb$ymax,
                         ...)   %>%
    leaflet::addLayersControl(overlayGroups = group)

  # leaflet::addPolygons(map = map, group = group,
  #   lng = c(bb$xmin, bb$xmin, bb$xmax, bb$xmax, bb$xmin),
  #   lat = c(bb$ymin, bb$ymax, bb$ymax, bb$ymin, bb$ymin)
  # )
}
########################## ########################### #
########################## ########################### #

if (FALSE) {

  ### MAP EXAMPLES using these helpers -- MUST DO load_all() for these to work
  # since pipe is not attached and ejam functions are internal, etc.

  shp <- testinput_shapes_2[1,]
  # shp <- testinput_shapes_2 # not working yet
  bb = EJAM:::shapefile2bboxdf(shp)
  whichblocks = EJAM:::getblocksrowsinbox(bb)

  ########################### #

  leaflet::leaflet() %>% map_add_shp(shp) %>% leaflet::addTiles() %>%
    # does draw all points:
    leaflet::addCircles(lng = blockpoints[whichblocks, lon],
                        lat = blockpoints[whichblocks, lat],
                        group="points") %>%
    EJAM:::map_add_bbox(bb, color="lightgreen")  %>%

    leaflet::addTiles(group = "OpenStreetMap") %>%
    leaflet::addProviderTiles("CartoDB.Voyager", group = "Carto Voyager") %>%
    leaflet::addLayersControl(
      baseGroups = c("Carto Voyager", "OpenStreetMap"),
      overlayGroups = c( "points", "boundingbox"),
      options = leaflet::layersControlOptions(collapsed=FALSE)
    )
  ########################### #

  leaflet::leaflet()  %>% leaflet::addTiles() %>% map_add_shp(shp) %>%
    # fails to draw all points - why? same for map_add_bbox() that only maps one bounding box
    map_add_pts(blockpoints[whichblocks, ])
  ########################### #

  # fails to draw all points -

  mapfast(shp) %>%

    EJAM:::map_add_pts(sitepoints = blockpoints[whichblocks, ], color="red") %>%
    EJAM:::map_add_bbox(bb) %>%

    leaflet::addTiles(group = "OpenStreetMap") %>%
    leaflet::addProviderTiles("CartoDB.Voyager", group = "Carto Voyager") %>%
    leaflet::addLayersControl(
      baseGroups = c("OpenStreetMap", "Carto Voyager"),
      overlayGroups = c( "points", "boundingbox"),
      options = leaflet::layersControlOptions(collapsed=FALSE)
    )

  ## or

  # fails to draw all points -
  leaflet::leaflet() %>% map_add_shp(shp) %>%

    map_add_pts(blockpoints[whichblocks, ], color="red",
                popup=popup_from_df(blockpoints[whichblocks,])) %>%
    map_add_bbox(bb) %>%

    leaflet::addTiles(group = "OpenStreetMap") %>%
    leaflet::addProviderTiles("CartoDB.Voyager", group = "Carto Voyager") %>%
    leaflet::addLayersControl(
      baseGroups = c("OpenStreetMap", "Carto Voyager"),
      overlayGroups = c("polygons", "points", "boundingbox"),
      options = leaflet::layersControlOptions(collapsed=FALSE)
    )


}
########################## ########################### #
########################## ########################### #

## other ####

########################### # ########################### # ########################### # ########################### #

#' Map - polygons - Use mapview package if available
#'
#' @param shapes like from shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE"))
#' @param col.regions passed to [mapview::mapview()]
#' @param map.types  passed to  [mapview::mapview()]
#' @param ... passed to mapview
#' @return like output of mapview function [mapview::mapview()],
#'   if mapview package is installed,
#'   when used with an input that is a spatial object as via [sf::read_sf()]
#' @examples
#'  \donttest{
#'   map_shapes_mapview(
#'     shapes_counties_from_countyfips(fips_counties_from_state_abbrev("DE"))
#'   )
#' }
#'
#' out = ejamit(testpoints_10[1,], radius = 20)
#' map_shapes_mapview(
#'   ejam2shapefile(out, save = FALSE),
#'   popup = popup_from_ejscreen(out$results_bysite)
#' )
#'
#' @export
#'
map_shapes_mapview <- function(shapes, col.regions = "green", map.types = "OpenStreetMap", ...) {

  if (!"package:mapview" %in% search()) {
    message("this function is a nice way to map counties etc. but requires the mapview package, which EJAM does not load")
    warning("mapview package would be needed and is not attached - checking if installed")
    junk <- try(find.package("mapview"), silent = TRUE)
    if (inherits(junk, "try-error")) {
      warning("mapview package does not appear to be installed")
      return(NULL)
    } else {
      warning("mapview package appears to be installed but not attached. Try using library(mapview) or require(mapview)")
      return(NULL)
    }
  } else {
    mapview::mapview(shapes, col.regions = col.regions, map.types = map.types, ...)
  }
}
########################### # ########################### # ########################### # ########################### #


#' Map - points - ggplot2 map of points in the USA - very basic map
#'
#' @param mydf data.frame with columns named lat and lon
#' @param dotsize optional, size of dot representing a point
#' @param ptcolor optional, color of dot
#' @param xlab optional, text for x label
#' @param ylab optional, text for y label
#' @param ... optional, passed to [ggplot2::labs()]
#'
#' @return a ggplot() object
#'
#' @examples \dontrun{
#'   mapfast_gg(testpoints_10)
#'
#'   pts <- read.table(textConnection(
#'   "lat lon
#'   39.5624775 -119.7410994
#'   42.38748056 -94.61803333"
#'   ),
#'   header = TRUE,
#'   as.is = TRUE
#'   )
#'   mapfast_gg(pts)
#'   # str(pts) # lon, not long
#'   }
#'
#' @export
#'
mapfast_gg <- function(mydf=data.frame(lat = 40, lon = -100)[0,],
                       dotsize = 1, ptcolor = "black",
                       xlab = "Longitude", ylab = "Latitude", ...) {

  plotout <- ggplot2::ggplot() +
    ggplot2::geom_polygon(data = ggplot2::map_data("usa"),
                          # Note the ggplot2 "usa" dataset
                          # longitude is called "long" but mydf calls it "lon"
                          ggplot2::aes(x = long, y = lat, group = group), fill = "gray", alpha = 0.75) +
    ggplot2::geom_point(  data = mydf,
                          ggplot2::aes(x = lon, y = lat), color = ptcolor, size = dotsize) +
    ggplot2::labs(x = xlab, y = ylab, ...)
  return(plotout)
}
############################ #


# color coded map by FIPS code
#
# state resolution map example is from  https://leafletjs.com/examples/choropleth/
#
# var map = L.map('map').setView([37.8, -96], 4);
#
# var tiles = L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', {
#   maxZoom: 19,
#   attribution: '&copy; <a href="http://www.openstreetmap.org/copyright">OpenStreetMap</a>'
# }).addTo(map);
#
# L.geoJson(statesData).addTo(map);
#
############################ #


#' Map - Open Google Maps in browser
#'
#' @param lat - Anything that can be handled by [sitepoints_from_any()].
#'   Leave unspecified to interactively browse to a .xlsx file that has lat,lon columns,
#'   or lat can be a data.frame with lat,lon column names in which case longitude should not be provided,
#'   such as \code{lat = testpoints_10[1,]}, or lat and lon can be separately provided as vectors.
#' @param lon longitude, or omit this parameter to provide points as the first parameter.
#' @param point logical optional, passed to [url_map_google()]
#' @param zoom zoomed out value could be 3 or 5, zoomed in default is 12
#' @param launch_browser logical, whether to launch browser
#' @return opens a browser window with Google Maps centered on the specified lat, lon
#' @examples # map_google(testpoints_10[1,])
#'
#' @export
#'
map_google <- function(lat, lon, zoom = 12, point = TRUE, launch_browser = TRUE) {

  urls = url_map_google(lat = lat, lon = lon, zoom = zoom, point = point)
  if (launch_browser && !shiny::isRunning()) {
    if (length(urls) > 1) {
      message("browsing to only the first URL out of ", length(urls))
    }
    browseURL(urls[1])
  }
  urls
}
########################################### #
