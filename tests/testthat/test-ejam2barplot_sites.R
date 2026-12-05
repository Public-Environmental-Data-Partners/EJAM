
test_that("ejam2barplot_sites works", {
  
  out <- copy(testoutput_ejamit_10pts_1miles)
  sites <- copy(out$results_bysite)
  topsites <- tail(sites[order(sites$pop), ], 3)

  expect_no_error({
    ejam2barplot_sites(out, "pop")
  })
  expect_no_error({
    ejam2barplot_sites(out, "pop", main = "TEST", xlab = "OTHER", ylab = "YLAB", topn = 17, sortby = FALSE, 
                       col = "red", cex.names = 0.5)
  })
  expect_no_error({
    x = ejam2barplot_sites(out, "pcthisp", sortby = -1 * out$results_bysite$ejam_uniq_id)
    x
  })
  expect_true('matrix' %in% class(x))
})
########################################################### #

test_that("plot_barplot_sites works", {
  
  out <- copy(testoutput_ejamit_10pts_1miles)
  sites <- copy(out$results_bysite)
  topsites <- tail(sites[order(sites$pop), ], 3)
  
  expect_no_error({
    x = plot_barplot_sites(topsites, "pop")
    x
  })
  expect_true('matrix' %in% class(x))
}) 
########################################################### #
########################################################### # 


test_that("plot_barplot_sitegroups works", {
  
  suppressWarnings({
    suppressMessages({
      junk <- capture_output({
        
        out <- ejamit_compare_types_of_places(
          testpoints_10[1:4, ],
          typeofsite = c("A", "B", "B", "C")
        )
        
      })
    })
  })
  
  expect_no_error({
    x = plot_barplot_sitegroups(out$results_bytype, names_d[1], topn = 3)
    x
    # ejam2barplot_sitegroups(out, "sitecount_unique", topn = 3, sortby = F)
    # ejam2barplot_sitegroups(out, "pop", topn = 3, sortby = F)
  })
  expect_true('matrix' %in% class(x))
})

########################################################### #

test_that("ejam2barplot_sitegroups works", {
  
  suppressWarnings({
    suppressMessages({
      junk <- capture_output({
        
        out <- ejamit_compare_types_of_places(
          testpoints_10[1:4, ],
          typeofsite = c("A", "B", "B", "C")
        )
        
      })
    })
  })
  
  expect_no_error( {
    ejam2barplot_sitegroups(out, names_these_ratio_to_avg[1], topn = 3)
    ejam2barplot_sitegroups(out, "sitecount_unique", topn = 3, sortby = F)
    x = ejam2barplot_sitegroups(out, "pop", topn = 3, sortby = F)
    x
  })
  expect_true('matrix' %in% class(x))
  
})
########################################################### #

test_that("the sites ggplot keeps ranked values and site labels together", {
  out <- testoutput_ejamit_100pts_1miles
  values <- out$results_bysite$ratio.to.avg.traffic.score
  rows <- head(order(values, decreasing = TRUE, na.last = NA), 30)
  p <- ejam2barplot_sites(out, "ratio.to.avg.traffic.score", topn = 30, style = "ggplot")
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
  p <- ejam2barplot_sites(out, "ratio.to.state.avg.traffic.score", names.arg = labels,
                         main = "Traffic", sortby = FALSE, topn = 10, style = "ggplot")
  expect_equal(p$data$value, c(1, 1.05, 2, 3))
  expect_equal(nlevels(p$data$name), 4L)
  expect_equal(unname(p$scales$get_scales("x")$labels), labels[1:4])
  expect_identical(p$scales$get_scales("fill")$name, "Ratio vs State Average")
  expect_identical(ggplot2::ggplot_build(p)$data[[1]]$fill, c("gray", "yellow", "orange", "red"))

  p <- ejam2barplot_sites(out, "state.pctile.traffic.score", style = "ggplot")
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
  expect_error(plot_barplot_sites(sites[5:6, ], "state.pctile.traffic.score", style = "ggplot"),
               "No plottable sites")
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
