
#' Helper - Barplot of ratios of indicators (at a site or all sites overall) to US or State average
#' @details
#'   Used by and similar to [ejam2barplot()], which is an easier way to do this!
#'
#'   This function requires you to specify single_location = TRUE when
#'   using the row_index param. The [ejam2barplot()] function just uses a sitenumber parameter.
#'
#' This function is more flexible than [plot_barplot_ratios()], which it relies on,
#'   since this lets you specify
#'   whether to use overall results from ejamit()$results_overall
#'   or just one site from ejamit()$results_bysite
#'
#' @param out the list of tables that is the output of ejamit() or a related function
#' @param varnames vector of indicator names that are colnames in out$results_overall or out$results_bysite,
#'   like names_d_ratio_to_state_avg or names_d_subgroups_ratio_to_state_avg,
#'   but not a mix of US and State ratios.
#' @param main title of plot - change this if you want to plot State ratios.
#'  If using state ratios, include the word "State" to have it try to infer what the legend should be
#' @param single_location set to TRUE and provide row_index to view one site,
#'  set to FALSE to view overall results from out$results_overall
#' @param row_index the number of the row to use from out$results_bysite, if single_location = TRUE.
#' @param ... passed to [plot_barplot_ratios()], to change color scheme etc.
#'
#' @examples
#' out <- testoutput_ejamit_100pts_1miles
#' ejam2barplot(out)
#'
#' out <- testoutput_ejamit_100pts_1miles
#' plot_barplot_ratios_ez(
#'   out,
#'   varnames = c(names_d_ratio_to_avg , names_d_subgroups_ratio_to_avg)
#' )
#'
#' out <- testoutput_ejamit_100pts_1miles
#' plot_barplot_ratios(
#'   unlist(out$results_overall[,
#'     c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg), with = FALSE])
#' )
#'
#' @export
#' @keywords internal
#'
plot_barplot_ratios_ez = function(out,
                                  varnames = c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg),
                                  main = "Residential Populations at the Analyzed Locations Compared to US Overall",
                                  single_location = FALSE, row_index = NULL, ...) {

  if (!single_location && !is.null(row_index)) {warning("ignoring row_index because single_location=TRUE")}
  if (single_location && is.null(row_index)) {stop("must specify row_index if single_location=TRUE")}
  if (single_location && !is.null(row_index)) {
    ## check if data.table (SHP is data.frame)
    if (is.data.table(out$results_bysite)) {
      data_to_plot <- unlist(out$results_bysite[row_index, varnames, with = FALSE])
    } else {
      data_to_plot <- unlist(out$results_bysite[row_index, varnames])
    }

  } else {
    ## check if data.table (SHP is data.frame)
    if (is.data.table(out$results_overall)) {
      data_to_plot <- unlist(out$results_overall[, varnames, with = FALSE])
    } else {
      data_to_plot <- unlist(out$results_overall[, varnames])
    }

  }

  plot_barplot_ratios(data_to_plot, main = main, ...)
}
############################################################################################# #


#' helper - Barplot of ratios of residential population percentages (or other scores) to averages (or other references)
#' @details
#'   See [plot_barplot_ratios_ez()] which is easier to use, or [ejam2barplot()] which is even easier.
#'
#'   If the parameter called main has the word "State" in it, then the legend
#'   will refer to "State Average" instead of "US Average" -- You cannot plot both types at the same time,
#'   so the ratio.to.us.d.overall parameter should be either
#'   just ratios to average in US or just ratios to average in State.
#' @param ratio.to.us.d.overall named list of a few ratios to plot, but see [ejam2barplot()]
#'   for an easier way to specify which indicator to show.
#'   An infinite ratio means the average is zero. Its bar has zero height
#'   and the note "Avg is zero".
#' @param shortlabels optional, names to use for plot - should be same length as named list ratio.to.us.d.overall
#' @param mycolorsavailable One color per ratio bin. The default bins are
#'   below 1.05, from 1.05 to below 2, from 2 to below 3, and at least 3.
#'   The shared defaults are
#'   gray, yellow, orange, and red. Cutoffs come from the ratio scheme in
#'   `global_defaults_package$default_color_coding`.
#' @param main optional, title for plot, like "Analyzed Locations Compared to US Overall",
#'   or if using state ratios, include the word "State" to have it try to infer what the legend should be
#' @param ylab optional, label for y axis
#' @param caption text for a key defining some terms that are abbreviations
#' @param vs optional, "us" or "state" - what the ratios are compared against, which
#'   controls the legend text. NULL (the default) infers it from whether the word
#'   "State" appears in main, the back-compatible behavior.
#' @inherit plot_barplot_ratios_ez examples
#' @seealso  [ejam2ratios()] [ejam2barplot()] [plot_barplot_ratios_ez()] [ejam2excel()]
#' @return ggplot should be returned
#'
#' @export
#'
plot_barplot_ratios <- function(ratio.to.us.d.overall,
                                shortlabels = NULL,
                                mycolorsavailable = ejscreen_color_defaults("ratio")$colorfills,
                                main = "Residential Populations at the Analyzed Locations Compared to US Overall",
                                ylab = "Ratio vs. Average",
                                caption = 'NH = "Non-Hispanic"\nNHA = "Non-Hispanic Alone" (alone = single race)',
                                vs = NULL # "us" or "state" = what the ratios compare against, controlling the legend text; NULL means infer it from whether the word "State" appears in main (back-compatible behavior)
                                ) {

  if (is.null(main) || "" %in% main) {main <- "Residential Populations at the Analyzed Locations Compared to US Overall"}
  if (is.null(vs)) {
    vs <- if (grepl("State", main, ignore.case = TRUE)) "state" else "us"
  } else {
    vs <- match.arg(tolower(vs[1]), c("us", "state"))
  }
  ########################################################## #
  # NOTES
  #
  #
  # **SOME GENERAL NOTES, DURING EJAM DEVELOPMENT**
  #
  # For plots in general, see:
  #
  # - <https://echarts4r.john-coene.com/articles/themes.html>
  # - <https://exts.ggplot2.tidyverse.org/gallery>
  #
  #
  # **For BARPLOTS, see/ merge/consolidate:**
  #
  # - output$report_plot_output <- renderPlot({report_plot()}) and report_plot <- reactive({ })
  #   in EJAM server for Short Report if  bar type
  # - output$summ_display_bar <- renderPlot({  }) contains its own plot code not a reactive
  #   in EJAM server for tab showing barplots in Detailed Results
  # - plot_barplot_ratios() drafted function in EJAM
  #
  #
  # **For BOXPLOTS, see:**
  #
  # - report_plot <- reactive({ })     and output$report_plot_output <- renderPlot({report_plot()})
  #    - in EJAM server for SHORT report if box type, and
  #    - in EJAM server for LONG report passed as a parameter
  # - plot_boxplot_ratios() is an older/obsolete related function
  #    (NOT in EJAM server for Detailed Results interactive views)
  #
  # - box/scatter examples in ggplot, <https://r-graph-gallery.com/89-box-and-scatter-plot-with-ggplot2.html>
  # - boxplots in base R, <https://www.r-bloggers.com/2023/09/how-to-reorder-boxplots-in-r-a-comprehensive-guide>
  #
  # **For HISTOGRAMS, see:**
  #
  # - output$summ_display_hist <- renderPlot   in EJAM server for interactive views
  ########################################################## #

  # ratio.to.us.d.overall <-   unlist(  out$results_overall[ , c(..names_d_ratio_to_avg, ..names_d_subgroups_ratio_to_avg )]  )
  # ratio.to.us.d.overall <- ratio.to.us.d()  # reactive already available
  # if (isTRUE(all.equal(names(ratio.to.us.d.overall), c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg)))) {
  #
  #
  # }
  if (any(duplicated(gsub("state_avg", "avg", unique(varinfo(names(ratio.to.us.d.overall), info = "varlist")$varlist))))) {
    stop("It looks like some of the ratio indicators are for ratio to US avg and others for State avg - cannot plot both at once")
  }

  if (is.null(shortlabels)) {
    shortlabels <- fixcolnames(names(ratio.to.us.d.overall), oldtype = "r", newtype = "shortlabel")
    shortlabels <- gsub("^Ratio to US avg", "", shortlabels)  # Remove the prefix
    shortlabels <- gsub("^Ratio to State avg", "", shortlabels)  # Remove the prefix
    supershortnames <- gsub(' \\(.*', '', gsub("People of Color", "POC", shortlabels))
    names(ratio.to.us.d.overall) <- supershortnames
  } else {
    names(ratio.to.us.d.overall) <- shortlabels
  }

  if (any(duplicated(names(ratio.to.us.d.overall)))) {
    warning("Some shortlabels are not unique, so they will be made unique by adding a number suffix.")
    names(ratio.to.us.d.overall) <- make.unique(names(ratio.to.us.d.overall), sep = " ")
  }
  if (isTRUE(getOption("shiny.testmode"))) set.seed(12345)
  values <- unlist(ratio.to.us.d.overall, use.names = FALSE)
  # Keep infinite ratios (the average is zero). The renderer draws them as
  # zero-height bars with a note. Drop only missing values.
  keep <- !is.na(values)
  plot_barplot_helper(
    values[keep], names(ratio.to.us.d.overall)[keep], main = main, ylab = ylab,
    vartype = paste0(vs, "ratio"), caption = caption, colorfills = mycolorsavailable
  )
}

# Draw ordered bars. Callers choose the observations, labels and comparison basis.
plot_barplot_helper <- function(value, labels, main, ylab, xlab = NULL, caption = NULL,
                              vartype = "raw", colorfills = NULL) {
  labels <- as.character(labels)
  labels[is.na(labels)] <- ""
  keys <- make.unique(labels)
  # A ratio is infinite when the average it is compared with is zero.
  # Keep that bar at zero height and say why.
  avg_is_zero <- vartype %in% c("usratio", "stateratio") & is.infinite(value)
  value[avg_is_zero] <- 0
  bars <- data.frame(name = factor(keys, levels = keys), value = value)
  p <- ggplot2::ggplot(bars, ggplot2::aes(x = .data$name, y = .data$value))
  if (vartype %in% c("usratio", "stateratio", "uspctile", "statepctile")) {
    p <- add_barplot_bins(p, vartype, colorfills)
  } else {
    p <- p + ggplot2::geom_col(fill = "steelblue")
  }
  if (any(avg_is_zero)) {
    p <- p + ggplot2::geom_text(data = bars[avg_is_zero, , drop = FALSE], label = "Avg is zero",
                                angle = 90, hjust = -0.1, size = 3.5)
  }

  p + ggplot2::scale_x_discrete(labels = stats::setNames(labels, keys)) +
    ggplot2::labs(x = xlab, y = ylab, title = main, caption = caption) +
    ggplot2::theme_bw() +
    ggplot2::theme(
      plot.title = ggplot2::element_text(size = 14, hjust = 0.5),
      axis.text.x = ggplot2::element_text(size = 12, angle = 45, hjust = 1, vjust = 1),
      axis.text.y = ggplot2::element_text(size = 12),
      axis.title.y = ggplot2::element_text(size = 13),
      legend.title = ggplot2::element_text(size = 12),
      legend.text = ggplot2::element_text(size = 10),
      legend.position = "bottom"
    ) + ggplot2::guides(fill = ggplot2::guide_legend(nrow = 2))
}

# Apply the same bin assignments to bar fills and legend keys.
add_barplot_bins <- function(p, vartype, colorfills) {
  ratio <- vartype %in% c("usratio", "stateratio")
  reference <- if (startsWith(vartype, "state")) "State" else "US"
  scheme <- ejscreen_color_defaults(if (ratio) "ratio" else "pctile")
  cuts <- scheme$colorbins
  if (is.null(colorfills)) colorfills <- scheme$colorfills
  # Keep the bin identity even if two bins use the same fill.
  bin_ids <- as.character(seq_along(colorfills))
  palette <- stats::setNames(as.character(colorfills), bin_ids)
  if (ratio) {
    fills <- ratio2color(p$data$value, colorbins = cuts, colorfills = palette)
    reference <- paste(reference, "Average")
    legend_title <- paste("Ratio vs", reference)
    legend_labels <- paste("All ratios vs", reference)
    if (length(cuts)) {
      middle <- if (length(cuts) > 1L) paste0(head(cuts, -1), "-<", tail(cuts, -1))
      legend_labels <- paste0(c(paste("Below", cuts[1]), middle,
                                paste("At least", tail(cuts, 1))), "x ", reference)
    }
    limits <- c(min(0, p$data$value), NA)
  } else {
    fills <- pctile2color(p$data$value, colorbins = cuts, colorfills = palette)
    legend_title <- paste(reference, "percentile")
    legend_labels <- scheme$colorlabels
    limits <- c(0, 100)
  }

  p$data$bin <- factor(names(fills), levels = rev(bin_ids))
  p <- p + ggplot2::geom_col(ggplot2::aes(fill = .data$bin), show.legend = TRUE) +
    ggplot2::scale_fill_manual(values = palette, labels = stats::setNames(legend_labels, bin_ids),
                               name = legend_title, drop = FALSE)
  if (ratio) p <- p + ggplot2::geom_hline(yintercept = 1)
  p + ggplot2::scale_y_continuous(limits = limits, expand = ggplot2::expansion(mult = c(0, 0.05)))
}
