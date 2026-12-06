################################################################# #


#' barplot comparing sites on 1 indicator, based on table of site data
#' a quick way to plot a calculated variable at each site, which ejam2barplot_sites() can't
#' @param results_bysite table like from ejamit()$results_bysite, a table of sites,
#'  one row per site, column names at least varname (and "ejam_uniq_id" if names.arg not specified)
#' @param varname name of a column in results_bysite, bar height
#' @param names.arg optional vector of labels on the bars, like short site names or IDs
#' @param main optional, for barplot
#' @param xlab optional, for barplot
#' @param ylab optional, for barplot, plain English version of varname, indicator that is bar height
#' @param sortby set to FALSE if you want to have no sorting, or to an increasing vector
#'   that provides the sort order
#' @param topn optional, show only the top n sites
#' @inheritParams ejam2barplot_sites
#'
#' @inherit ejam2barplot_sites examples
#'
#' @inherit ejam2barplot_sites return
#' @seealso [ejam2barplot_sites()]
#'
#' @export
#'
plot_barplot_sites <- function(results_bysite, varname = "pctlowinc", names.arg = NULL,
                               main = "Comparison of Sites", xlab = "Sites", ylab = NULL,
                               sortby = NULL, topn = 5, ..., style = c("ggplot", "base")) {

  if (missing(results_bysite) || !is.data.frame(results_bysite)) {
    stop("results_bysite table required, such as from ejamit()$results_bysite")
  }
  style <- match.arg(style)
  if (length(varname) != 1L || !(varname %in% names(results_bysite))) {
    stop("varname must name one column in results_bysite")
  }
  value <- results_bysite[[varname]]
  metadata <- EJAM::map_headernames
  if (is.null(ylab)) ylab <- fixcolnames(varname, "r", "shortlabel", metadata)
  if (is.null(names.arg)) names.arg <- results_bysite$ejam_uniq_id
  if (is.null(sortby)) sortby <- value
  rows <- seq_along(value)
  if (!identical(sortby, FALSE)) {
    if (length(sortby) != length(rows)) stop("sortby must have one value per site")
    rows <- order(sortby, decreasing = TRUE)
  }
  if (length(topn) != 1L || !is.numeric(topn) || is.na(topn) ||
      topn < 1 || topn != floor(topn)) stop("topn must be a positive whole number")
  if (style == "ggplot") {
    if (...length()) stop("Base graphics arguments in ... require style = 'base'")
    if (!is.numeric(value)) stop("ggplot bar heights must be numeric")
    if (is.null(names.arg)) names.arg <- seq_along(value)
    if (length(names.arg) != length(value)) stop("names.arg must have one label per site")
    vartype <- fixcolnames(varname, "r", "vartype", metadata)
    eligible <- is.finite(value)
    # An infinite ratio (the average is zero) stays, as a zero-height bar with a note.
    if (vartype %in% c("usratio", "stateratio")) eligible <- !is.na(value)
    if (vartype %in% c("uspctile", "statepctile")) {
      eligible <- eligible & value >= 0 & value <= 100
    }
    rows <- rows[eligible[rows]]
    if (!length(rows)) stop("No plottable sites for ", varname)
    if (any(!eligible)) {
      message("Excluded ", sum(!eligible), " of ", length(value),
              " rows with unplottable values for ", varname, " before selecting bars.")
    }
  }
  rows <- head(rows, min(topn, length(rows)))
  if (style == "ggplot") {
    p <- plot_barplot_helper(value[rows], names.arg[rows], main = main,
                             xlab = xlab, ylab = ylab, vartype = vartype)
    if (varname %in% EJAM::names_pct_as_fraction_ejamit) {
      p <- p + ggplot2::scale_y_continuous(labels = scales::label_percent())
    }
    return(p)
  }
  graphics::barplot(height = value[rows], names.arg = names.arg[rows],
                    main = main, xlab = xlab, ylab = ylab, ...)

}
################################################################# #


#' barplot comparing groups of sites on 1 indicator, based on table of grouped site data
#'
#' @param results_bytype table like from ejamit_compare_types_of_places()$results_bytype,
#'  a table of site groups,
#'  one row per type (group), column names at least varname (and "ejam_uniq_id" if names.arg not specified)
#' @param varname name of a column in results_bytype, bar height
#' @param names.arg Optional group labels. With an older saved results table,
#'   pass `names.arg = out$types` to recover the original group names.
#' @param main optional, for barplot
#' @param xlab optional, for barplot
#' @param ylab optional, for barplot, plain English version of varname, indicator that is bar height
#' @param sortby set to FALSE if you want to have no sorting, or to an increasing vector
#'   that provides the sort order
#' @param topn optional, show only the top n groups (site types) -- Does not show all
#'   by default -- only shows top n groups.
#' @param ... Arguments passed to [plot_barplot_sites()].
#' @inheritParams ejam2barplot_sites
#' @seealso [ejam2barplot_sitegroups()]
#'
#' @inherit ejam2barplot_sitegroups examples
#'
#' @inherit ejam2barplot_sites return
#'
#' @export
#'
plot_barplot_sitegroups = function(results_bytype, varname = "Demog.Index", names.arg = NULL,
                                   main = "Sites by Type", xlab = "Groups or Types of Sites", ylab = NULL,
                                   sortby = NULL, topn = 10, ..., style = c("ggplot", "base")) {
  if (missing(results_bytype) || !is.data.frame(results_bytype)) {
    stop("results_bytype table required, such as from ejamit_compare_types_of_places()$results_bytype")
  }
  if (!(varname %in% colnames(results_bytype))) {
    stop("varname must be in colnames(results_bytype)")
  }
  if (is.null(names.arg)) {
    names.arg <- results_bytype[["types"]]
    if (is.null(names.arg)) names.arg <- results_bytype[["ejam_uniq_id"]]
    if (all(is.na(names.arg))) {
      message("Group names are unavailable. Using row numbers. Supply names.arg = out$types for group names.")
      names.arg <- seq_len(nrow(results_bytype))
    }
  }

  plot_barplot_sites(results_bysite = results_bytype, varname = varname, names.arg = names.arg,
                     main = main, xlab = xlab, ylab = ylab,
                     sortby = sortby, topn = topn, ..., style = match.arg(style))
}
################################################################# #


#' Barplot comparing sites on 1 indicator, based on full output of ejamit()
#'
#' By default, the selected indicator determines both bar height and site order.
#' The sites with the highest values appear first.
#' @param ejamitout list like output of ejamit(), where one element is table of sites,
#'  one row per site, column names at least varname (and "ejam_uniq_id" if names.arg not specified)
#' @param varname name of a column in results_bysite, bar height
#' @param names.arg optional vector of labels on the bars, like short site names or IDs
#' @param main optional, for barplot
#' @param xlab optional, for barplot
#' @param ylab optional, for barplot, plain English version of varname, indicator that is bar height
#' @param sortby set to FALSE if you want to have no sorting, or to an increasing vector
#'   that provides the sort order
#' @param topn optional, show only the top n sites -- Does not show all sites
#'   by default -- only shows top n sites.
#' @param style `"ggplot"` (default) returns a
#'   ggplot with the styling used by [ejam2barplot()]. US and state ratios
#'   use the configured ratio colors and a reference line at one. Percentiles
#'   use the configured percentile colors. Other numeric columns use one fill.
#'   Indicators stored as fractional percentages have percentage axis labels.
#'   The ggplot ranks finite values (percentiles must also be in 0 to 100).
#'   An infinite ratio means the average is zero. Its bar has zero height
#'   and the note "Avg is zero".
#'   Use `style = "base"` for base graphics arguments or bar midpoints.
#' @param ... Arguments passed to [graphics::barplot()] with `style = "base"`.
#'   Customize the ggplot by adding ggplot2 layers to the returned object.
#'   Use `ggplot2::coord_cartesian(ylim = ...)` to zoom. Adding a new y scale
#'   replaces the built-in limits and axis formatting.
#'
#' @return A ggplot object by default. With `style = "base"`, the bar midpoints
#'   from [graphics::barplot()].
#' @seealso [plot_barplot_sites()]
#' @examples
#' out <- testoutput_ejamit_100pts_1miles
#'
#' # Rank by ratio to average. A traffic ratio of 2 means twice the US average.
#' ejam2barplot_sites(out, "ratio.to.avg.traffic.score", topn = 30)
#'
#' # Rank by percentile, using the US or the state as the reference.
#' ejam2barplot_sites(out, "pctile.traffic.score", topn = 30)
#' ejam2barplot_sites(out, "state.pctile.traffic.score", topn = 30)
#'
#' # Rank by the percentage of nearby residents with low income.
#' # pctlowinc is stored as a fraction. The axis displays 0.35 as 35%.
#' ejam2barplot_sites(out, "pctlowinc", topn = 30,
#'                    ylab = "Residents with low income (%)")
#'
#' # Rank by the traffic score in its original units.
#' ejam2barplot_sites(out, "traffic.score", topn = 30)
#'
#' # Quickly compare top few sites by population count nearby
#' out <- data.table::copy(testoutput_ejamit_10pts_1miles)
#' ejam2barplot_sites(out, "pop")
#'
#' # Use base graphics to set the site label size.
#' ejam2barplot_sites(out, "traffic.score", topn = 10, cex.names = 0.8, style = "base")
#'
#' # Sort by site id
#' ejam2barplot_sites(out, "blockcount_near_site", topn = 10,
#'   sortby = -1 * out$results_bysite$ejam_uniq_id)
#'
#' # Plot a calculated variable
#' sites <- data.table::copy(out$results_bysite)
#' sites$log_traffic = log10(sites$traffic.score)
#' plot_barplot_sites(sites, "log_traffic", ylab = "Traffic Score (log10 scale)", topn = 10)
#'
#' # On a large monitor, 100 sites with legible labels if the window is wide enough
#' ejam2barplot_sites(testoutput_ejamit_100pts_1miles, topn = 100, cex.names = 0.4, style = "base")
#'
#' @export
#'
ejam2barplot_sites <- function(ejamitout, varname = "pctlowinc", names.arg = NULL,
                               main = "Comparison of Sites", xlab = "Sites", ylab = NULL,
                               sortby = NULL, topn = 5,
                               ..., style = c("ggplot", "base")) {

  if (!("results_bysite" %in% names(ejamitout))) {
    stop("ejamitout must be a list such as from ejamit(), with one element of the list being a table named results_bysite")
  }
  plot_barplot_sites(
    results_bysite = ejamitout$results_bysite,
    varname = varname,
    names.arg = names.arg,
    main = main, xlab = xlab, ylab = ylab,
    sortby = sortby, topn = topn,
    ..., style = match.arg(style)
  )
}
################################################################# #


#' Barplot comparing groups of sites on 1 indicator, for output of ejamit_compare_types_of_places()
#' easy high-level function for getting a quick look at top few groups of sites
#' @param ejamitout list that is output of ejamit_compare_types_of_places(), where one element is
#'   a table named results_bytype
#' @param varname name of a column in results_bytype, bar height
#' @param names.arg optional vector of labels on the bars, like the types of sites represented by each group
#' @param main optional, for barplot
#' @param xlab optional, for barplot
#' @param ylab optional, for barplot, plain English version of varname, indicator that is bar height
#' @param sortby set to FALSE if you want to have no sorting, or to an increasing vector
#'   that provides the sort order
#' @param topn optional, show only the top n groups (site types) -- Does not show all
#'   by default -- only shows top n groups.
#' @inheritParams plot_barplot_sitegroups
#' @param ... Arguments passed to [plot_barplot_sitegroups()].
#' @seealso [plot_barplot_sitegroups()]
#' @details see [ejamit_compare_types_of_places()] for more examples
#' @examples
#'  out <- ejamit_compare_types_of_places(testpoints_10[1:4, ],
#'    typeofsite <- c("A", "B", "B", "C"))
#'    cbind(Rows_or_length = sapply(out, NROW))
#'
#'  ejam2barplot_sitegroups(out, "sitecount_unique", topn = 3, sortby = FALSE)
#'
#' @inherit ejam2barplot_sites return
#'
#' @export
#'
ejam2barplot_sitegroups <- function(ejamitout, varname = "pctlowinc", names.arg = NULL,
                                    main = "Sites by Type", xlab = "Groups or Types of Sites", ylab = NULL,
                                    sortby = NULL, topn = 10, ..., style = c("ggplot", "base")) {

  if (!("results_bytype" %in% names(ejamitout))) {
    stop("ejamitout must be a list such as from ejamit_compare_types_of_places(), with one element of the list being a table named results_bytype")
  }
  if (is.null(names.arg)) {names.arg <-  ejamitout$types}
  plot_barplot_sitegroups(
    results_bytype = ejamitout$results_bytype,
    varname = varname,
    names.arg = names.arg,
    main = main, xlab = xlab, ylab = ylab,
    sortby = sortby, topn = topn,
    ..., style = match.arg(style)
  )
}
################################################################# #
