test_that("both site plotting functions default to ggplot and support base graphics", {
  out <- testoutput_ejamit_10pts_1miles
  sites <- out$results_bysite
  expect_s3_class(ejam2barplot_sites(out, "pop"), "ggplot")
  expect_s3_class(plot_barplot_sites(sites, "pop"), "ggplot")

  midpoints <- ejam2barplot_sites(out, "pop", topn = 17, sortby = FALSE,
                                  col = "red", cex.names = 0.5, style = "base")
  expect_true(is.matrix(midpoints))
  expect_equal(length(midpoints), nrow(sites))
  expect_true(is.matrix(plot_barplot_sites(sites, "pop", style = "base")))
  expect_error(ejam2barplot_sites(out, "pop", cex.names = 0.5), "style = 'base'")
})

test_that("grouped plots default to ggplot and support base graphics", {
  suppressMessages(capture_output({
    out <- ejamit_compare_types_of_places(testpoints_10[1:4, ],
                                          typeofsite = c("A", "B", "B", "C"))
  }))
  groups <- out$results_bytype
  expect_identical(groups$ejam_uniq_id, out$types)
  expect_identical(out$results_overall$typeofsite, out$types)
  p <- plot_barplot_sitegroups(groups, "sitecount_unique")
  q <- ejam2barplot_sitegroups(out, "sitecount_unique")
  for (plot in list(p, q)) {
    expect_s3_class(plot, "ggplot")
    expect_equal(ggplot2::ggplot_build(plot)$data[[1]]$y, c(2, 1, 1))
    expect_identical(as.character(plot$data$name), c("B", "A", "C"))
  }
  legacy <- data.frame(ejam_uniq_id = NA_character_, sitecount_unique = c(1, 2, 1))
  expect_message(p <- plot_barplot_sitegroups(legacy, "sitecount_unique"), "Using row numbers")
  expect_identical(as.character(p$data$name), c("2", "1", "3"))
  p <- plot_barplot_sitegroups(legacy, "sitecount_unique", names.arg = out$types)
  expect_identical(as.character(p$data$name), c("B", "A", "C"))

  ratio <- ejam2barplot_sitegroups(out, names_these_ratio_to_avg[1])
  expect_equal(ggplot2::ggplot_build(ratio)$data[[2]]$yintercept, 1)

  expect_true(is.matrix(plot_barplot_sitegroups(groups, "pop", style = "base")))
  midpoints <- ejam2barplot_sitegroups(out, "sitecount_unique", style = "base",
                                      cex.names = 0.5, ylim = c(0, 3))
  expect_true(is.matrix(midpoints))
  expect_length(midpoints, 3)
  expect_no_error(graphics::abline(h = 1))
})

test_that("the sites ggplot keeps ranked values and site labels together", {
  out <- testoutput_ejamit_100pts_1miles
  values <- out$results_bysite$ratio.to.avg.traffic.score
  rows <- head(order(values, decreasing = TRUE, na.last = NA), 30)
  p <- ejam2barplot_sites(out, "ratio.to.avg.traffic.score", topn = 30)
  built <- ggplot2::ggplot_build(p)
  expect_equal(p$data$value, values[rows])
  expect_identical(as.character(p$data$name), as.character(out$results_bysite$ejam_uniq_id[rows]))
  expect_identical(built$data[[1]]$fill, ratio2color(values[rows]))
  expect_equal(built$data[[2]]$yintercept, 1)
  expect_identical(p$scales$get_scales("fill")$name, "Ratio vs US Average")
})

test_that("site ggplots use the indicator's reference, units, and original row labels", {
  sites <- data.frame(ejam_uniq_id = 1:6,
                      ratio.to.state.avg.traffic.score = c(1, 1.05, 2, 3, Inf, NA),
                      state.pctile.traffic.score = c(79.9, 80, 90, 100, 101, NA),
                      custom = c(-1, 0, 4, 3, 5, 8))
  out <- list(results_bysite = sites)
  labels <- c("Same", "B", "Same", "D", "E", "F")
  expect_message(
    p <- ejam2barplot_sites(out, "ratio.to.state.avg.traffic.score", names.arg = labels,
                           main = "Traffic", sortby = FALSE, topn = 10),
    "Excluded 1 of 6 rows"
  )
  # The infinite ratio stays as a zero-height bar with a note. The missing one is left out.
  expect_equal(p$data$value, c(1, 1.05, 2, 3, 0))
  expect_equal(nlevels(p$data$name), 5L)
  expect_equal(unname(p$scales$get_scales("x")$labels), labels[1:5])
  expect_identical(p$scales$get_scales("fill")$name, "Ratio vs State Average")
  built <- ggplot2::ggplot_build(p)
  expect_identical(built$data[[1]]$fill, c("gray", "yellow", "orange", "red", "gray"))
  expect_identical(built$data[[3]]$label, "Avg is zero")
  expect_equal(as.numeric(built$data[[3]]$x), 5)

  expect_message(p <- ejam2barplot_sites(out, "state.pctile.traffic.score"), "Excluded 2 of 6 rows")
  expect_equal(p$data$value, c(100, 90, 80, 79.9))
  expect_identical(ggplot2::ggplot_build(p)$data[[1]]$fill, c("red", "orange", "yellow", "gray"))
  expect_identical(p$scales$get_scales("fill")$name, "State percentile")
  expect_length(p$layers, 1L)

  p <- plot_barplot_sites(sites, "custom", sortby = sites$ejam_uniq_id, topn = 6,
                          xlab = "Station", ylab = "Score", style = "ggplot")
  expect_equal(ggplot2::ggplot_build(p)$data[[1]]$y, rev(sites$custom))
  expect_equal(p$labels$x, "Station")
  expect_equal(p$labels$y, "Score")
  expect_null(p$scales$get_scales("fill"))

  # A separate ranking vector selects the bars and their matching labels.
  p <- ejam2barplot_sites(out, "custom", sortby = c(20, 60, 40, 50, 30, 10),
                         names.arg = labels, topn = 3)
  expect_equal(p$data$value, sites$custom[c(2, 4, 3)])
  expect_equal(unname(p$scales$get_scales("x")$labels), labels[c(2, 4, 3)])
  expect_error(plot_barplot_sites(sites[5:6, ], "state.pctile.traffic.score", style = "ggplot"),
               "No plottable sites")
})

test_that("fractional indicators keep their values and display percentage ticks", {
  out <- list(results_bysite = data.frame(pctlowinc = c(0.35, 0.4)))
  p <- ejam2barplot_sites(out)
  expect_equal(ggplot2::ggplot_build(p)$data[[1]]$y, c(0.4, 0.35))
  expect_identical(p$scales$get_scales("y")$get_labels(c(0.35, 0.4)), c("35%", "40%"))
})

test_that("site percentiles use the configured standard bins and legend labels", {
  scheme <- list(colorbins = c(50, 90), colorfills = c("gray", "gold", "gold"),
                 colorlabels = c("Below 50", "50 to below 90", "At least 90"))
  local_mocked_bindings(ejscreen_color_defaults = function(type) {
    expect_identical(type, "pctile")
    scheme
  })
  sites <- data.frame(pctile.traffic.score = c(49, 50, 90))
  p <- plot_barplot_sites(sites, "pctile.traffic.score", sortby = FALSE, style = "ggplot")
  built <- ggplot2::ggplot_build(p)
  scale <- built$plot$scales$get_scales("fill")
  expect_identical(built$data[[1]]$fill, scheme$colorfills)
  expect_identical(as.character(scale$get_labels()), rev(scheme$colorlabels))
  expect_identical(scale$name, "US percentile")
})
