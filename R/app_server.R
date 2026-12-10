#' app_server - EJAM app server
#'
#' @param input,output,session Internal parameters for shiny app.
#'     DO NOT REMOVE.
#' @rawNamespace import(shiny, except = c(dataTableOutput, renderDataTable))
#' @import data.table
#' @importFrom data.table ":="
#' @import shinycssloaders
#'
#' @importFrom magrittr '%>%'
#' @importFrom grDevices dev.off png heat.colors colors colorRampPalette palette.colors
#' @importFrom graphics abline barplot legend points boxplot text
#' @importFrom methods Summary as formalArgs functionBody is
#' @importFrom stats aggregate density na.omit quantile runif setNames addmargins ecdf line lm median na.exclude predict reorder weighted.mean
#' @importFrom utils unzip data download.file installed.packages object.size read.csv stack tail URLencode askYesNo browseURL capture.output combn edit getFromNamespace getSrcFilename glob2rx head str write.csv zip
#'
#' @rawNamespace import(dplyr, except = c(first, last, between))
#'
#' @keywords internal
#'
app_server <- function(input, output, session) {

  # Usage analytics (PostHog), only on a deploy that has a PostHog project key: see utils_usage_analytics.R.
  # usage_track() sends one event; with no key it does nothing. The events are sent from the sections
  # on site selection (search for "USAGE ANALYTICS"), the Start Analysis observer, and the downloads.
  usage_on <- usage_analytics_on()
  usage_track <- function(event, ...) {if (usage_on) {usage_event(session, event, ...)}}

  # Key reactives include these:
  ##  data_uploaded   reactive holds selected latlon points or shapefiles. It is defined later.
  ##  data_processed  reactive holds results of analysis, like output of doaggregate(getblocksnearby(points)), or a subset of output of ejamit()


  # SETUP: ####

  hideTab(inputId = 'all_tabs', target = 'Advanced Settings')
  data_processed <-  reactiveVal(NULL) # initialized so it can be set later in reaction to an event, using data_processed(newvalue)
  analysis_complete <- reactiveVal(FALSE)

  # shinyjs::enable() does not clear aria-disabled/tabindex on Shiny 1.14
  # download links that were created with enabled = FALSE.
  download_button_selector <- function(id) {
    jsonlite::toJSON(paste0("#", id), auto_unbox = TRUE)
  }
  download_button_disable_js <- function(id) {
    shinyjs::runjs(sprintf(
      "$(%s).addClass('disabled').attr({'aria-disabled':'true','tabindex':'-1','disabled':'disabled'}).prop('disabled', true);",
      download_button_selector(id)
    ))
  }
  download_button_enable_js <- function(id) {
    shinyjs::runjs(sprintf(
      "$(%s).removeClass('disabled').removeAttr('aria-disabled').removeAttr('tabindex').removeAttr('disabled').prop('disabled', false);",
      download_button_selector(id)
    ))
  }

  sanitized_standard_analysis_title <- reactive({
    global_or_param("sanitize_text")(input$standard_analysis_title)
  })
  sanitized_analysis_title <- reactive({
    global_or_param("sanitize_text")(input$analysis_title)
  })
  sanitized_an_threshgroup1 <- reactive({
    global_or_param("sanitize_text")(input$an_threshgroup1)
  })
  sanitized_an_threshgroup2 <- reactive({
    global_or_param("sanitize_text")(input$an_threshgroup2)
  })
  sanitized_radius_now <- reactive({
    req(input$radius_now)
    global_or_param("sanitize_numeric")(input$radius_now)
  })
  ################################################################### #
  # testing/dev mode settings ####
  observe({
    req(input$testing)
    if (input$testing) {message("testing == TRUE \n ")} else {message("testing == FALSE \n----------------------\n")}
  })
  observe({
    if (length(global_or_param("default_shiny.testmode")) > 0  ) { # allow params in ejamapp() to override default
      if (!isTRUE(global_or_param("default_shiny.testmode"))) {
        updateRadioButtons(session = session, inputId = "shiny.testmode", selected = FALSE)
        # if (!isTRUE(getOption("shiny.testmode"))) {
        #   options(shiny.testmode = FALSE)
        # }
      } else {
        updateRadioButtons(session = session, inputId = "shiny.testmode", selected = TRUE)
        options(shiny.testmode = TRUE)
      }
    }
  }, priority = 1)
  observe({
    req(input$shiny.testmode)
    if (input$shiny.testmode) {
      options(shiny.testmode = TRUE)
      message('shiny.testmode == TRUE\n')
    } else {
      if (!isTRUE(getOption("shiny.testmode"))) {
        options(shiny.testmode = FALSE)
        message('shiny.testmode == FALSE\n')
      }
    }
  }, priority = 2)

  ################################################################### #
  # *** As of Shiny 1.6.0, we recommend using bindEvent() instead of eventReactive() and observeEvent().
  # When bindEvent() is used with reactive() and observe(), it does the same as eventReactive() and observeEvent().
  # When bindEvent() is used with reactive(), it creates a new reactive expression object.
  # When bindEvent() is used with observe(), it alters the observer in place. It can only be used with observers which have not yet executed.
  # In many cases, it makes sense to use bindEvent() along with bindCache(), because they each can reduce the amount of work done on the server. For example, you could have sliderInputs x and y and a reactive() that performs a time-consuming operation with those values. Using bindCache() can speed things up, especially if there are multiple users. But it might make sense to also not do the computation until the user sets both x and y, and then clicks on an actionButton named go.
  # -- can also be used with render functions (like renderText() and renderPlot()).
  # To use both caching and events, the object should first be passed to bindCache(), then bindEvent(). For example:
  #
  #   r <- reactive({
  #     Sys.sleep(2)  # Pretend this is an expensive computation
  #     input$x * input$y
  #   }) %>%
  #     bindCache(input$x, input$y) %>%
  #     bindEvent(input$go)
  #   Anything that consumes r() will take a reactive dependency on the event expression given to bindEvent(), and not the cache key expression given to bindCache(). In this case, it is just input$go.

  #. ####
  # ___ BUTTONS/TABS (events: Go to tab/ Help/ Start analysis) ####

  ## To see names of tabs defined in UI:
  #      x = find_in_files("tab(|set)Panel[^,]*,", filename_pattern = "app_ui.R", whole_line = T, quiet = T)
  #      cbind(x[[1]])
  # was this:
  # 68   "        tabPanel(title = 'About',"
  # 505  "        tabPanel(title = \"See Results\","
  # 513  "                 tabsetPanel(id = 'results_tabs',"
  # 574  "                             tabPanel(title = 'Details',"
  # 590  "                                            tabPanel(title = 'Site-by-Site Table',"
  # 622  "                                            tabPanel(id = \"plot_average\","
  # 654  "                                            ),  # end of tabPanel(title = 'Plot Average Scores',"
  # 658  "                                            tabPanel(id = \"plot_range\","
  # 712  "                               tabPanel(title = 'Written Report',"
  # 1025 "        tabPanel(title = \"Advanced Settings\","


  ##     -------------------------- BUTTONS to switch tabs ---------------------- #

  # (to navigate if clickable tab controls are "hidden")

  ## "back to site selection" buttons (to go back to site selection tab from results tab)
  observeEvent(input$back_to_site_sel,  {updateTabsetPanel(session = session, inputId = 'all_tabs', selected = 'Site Selection')})  # might not  be used
  observeEvent(input$back_to_site_sel2, {updateTabsetPanel(session = session, inputId = 'all_tabs', selected = 'Site Selection')})
  ## "return to results" button (to go from site selection to results)
  observeEvent(input$return_to_results, {updateTabsetPanel(session = session, inputId = "all_tabs", selected = "See Results")})  # updateTabsetPanel(session, 'results_tabs', 'Summary')
  ## "return to results" button, shown once data_processed()
  observe({
    if (isTruthy(data_processed())) {
      shinyjs::show(id = 'return_to_results')
    } else {
      shinyjs::hide(id = 'return_to_results')
    }
  })
  ##    --------------------------  TABS to show/hide    -------------------------- -

  ## start app without showing Results since no analysis done yet?
  hideTab(inputId = 'all_tabs', target = 'See Results')
  ## note the app will show and select the results tab once results are finished processing

  ## hide vs show ADVANCED tab at start  ---------------------- #

  ## hide vs show ADVANCE tab on button click (button in 'About EJAM' tab)
  ## and toggle to show hide or show button not both

  observeEvent(input$ui_show_advanced_settings, {
    showTab(inputId = 'all_tabs', target = 'Advanced Settings')
    shinyjs::show(id = "ui_hide_advanced_settings")
    shinyjs::hide(id = "ui_show_advanced_settings")
  }, ignoreInit = TRUE)

  observeEvent(input$ui_hide_advanced_settings, {
    hideTab(inputId = 'all_tabs', target = 'Advanced Settings')
    shinyjs::hide(id = "ui_hide_advanced_settings")
    shinyjs::show(id = "ui_show_advanced_settings")
  })
  # initial state (or if input$show_advanced_settings is changed in the adv. tab)
  observe({
    req(input$show_advanced_settings)
    if (!isTRUE(as.logical(input$show_advanced_settings))) {
      hideTab(inputId = 'all_tabs', target = 'Advanced Settings')
      isolate({
        if (input$can_show_advanced_settings) {
          shinyjs::show(id = "ui_show_advanced_settings")
          shinyjs::hide(id = "ui_hide_advanced_settings")
        }
      })
    } else {
      cat("will show tab \n")
      showTab(inputId =  "all_tabs", target = 'Advanced Settings')
      isolate({
        if (input$can_show_advanced_settings) {
          shinyjs::show(id = "ui_hide_advanced_settings")
          shinyjs::hide(id = "ui_show_advanced_settings")
        }
      })
    }
  }, priority = 10)


  ## hide vs show ABOUT tab  ---------------------- #
  if (isTRUE(global_or_param("default_hide_about_tab"))) {
    hideTab(inputId = 'all_tabs', target = 'About')
  }
  ## hide vs show WRITTEN REPORT tab ---------------------- #
  if (global_or_param("default_hide_written_report")) {
    hideTab(inputId = 'results_tabs', target = 'Written Report')
  }

  ## hide vs show BARPLOTS tab  ---------------------- #
  if (global_or_param("default_hide_plot_barplot_tab")) {
    hideTab(inputId = 'details_subtabs', target = 'Plot Average Scores')
  }

  ## hide vs show HISTOGRAMS tab  ---------------------- #
  if (global_or_param("default_hide_plot_histo_tab")) {
    hideTab(inputId = 'details_subtabs', target = 'Plot Full Range of Scores')
  }

  ## advanced tab provides size cap on file uploads  ---------------------- #

  # max_mb_upload_react is a PURE reactive: it reads input$max_mb_upload and returns the value
  # clamped to [minmax_mb_upload, maxmax_mb_upload] (or the default if unset). It has NO
  # side-effects. The observe below applies the side-effects (reflect the clamped value back into
  # the widget, set shiny.maxRequestSize, reset the file inputs so a too-large upload can be retried
  # under the new cap). Previously the reactive called updateNumericInput() inside itself -- a
  # side-effect-in-a-reactive anti-pattern.
  max_mb_upload_react <- reactive({
    x <- as.numeric((input$max_mb_upload))
    if (is.null(x) || is.na(x) || length(x) == 0) {
      x <- global_or_param("default_max_mb_upload") #?
    } else {
      if (x > global_or_param("maxmax_mb_upload")) {x <- global_or_param("maxmax_mb_upload")}
      if (x < global_or_param("minmax_mb_upload")) {x <- global_or_param("minmax_mb_upload")}
    }
    x
  })
  observe({
    x <- max_mb_upload_react()
    # reflect the clamped/default value back in the widget (this side-effect moved here out of the reactive)
    shiny::updateNumericInput(session = session, inputId = "max_mb_upload", value = x)
    # Adjusts cap on file size user can upload, and resets file inputs in case
    #   last attempt failed due to size, so you can retry with new cap.
    options(shiny.maxRequestSize = x * 1024^2)
    ids_of_fileInput_lines <- c("ss_upload_latlon", "ss_upload_shp",
                                "ss_upload_frs", "ss_upload_program","ss_upload_fips")
    for (idx in ids_of_fileInput_lines) {shinyjs::reset(idx)}
    # *** and also note   ns("pointsfile") and  ns("shapefile")  in  modules should be added and handled if those modules get used
  })
  # output$max_mb_upload_react_txt <- renderText({
  #   paste0("Maximum file size allowed for upload: ", max_mb_upload_react(), " MB")
  # })

  ## buttons to see help info  ---------------------- #

  observeEvent(input$latlon_help, {
    showModal(modalDialog(HTML(global_or_param("latlon_help_msg")), easyClose = TRUE))})
  observeEvent(input$frs_help, {
    showModal(modalDialog(HTML(global_or_param("frs_help_msg")),    easyClose = TRUE))})
  observeEvent(input$epa_program_help, {
    showModal(modalDialog(HTML(global_or_param("epa_program_help_msg")), easyClose = TRUE))})
  observeEvent(input$fips_help, {
    showModal(modalDialog(HTML(global_or_param("fips_help_msg")),   easyClose = TRUE))})
  observeEvent(input$shp_help, {
    showModal(modalDialog(HTML(global_or_param("shp_help_msg")),    easyClose = TRUE))})
  # . --------------------------------------------------------------- ####
  #. ####

  # ______ SELECT SITES ________####
  #. ####

  naics_counts_filtered <- reactive({
    if (input$naics_digits_shown == "detailed") {
      naics_counts # [nchar(naics_counts$NAICS) %in% 2:6, ]
    } else {
      naics_counts[nchar(naics_counts$NAICS) == 3, ]
    }
  })

  # update default of initial NAICS input options (since using server side and it starts as NULL to load faster) ###
  observeEvent(session$clientData, {
    updateSelectizeInput(session = session, inputId = 'default_naics', # in advanced tab
                         ## use named list version, grouped by first two code numbers
                         choices = setNames(naics_counts$NAICS, naics_counts$label_w_subs),
                         selected = global_or_param("default_naics"),
                         server = TRUE)
  }, once = TRUE)
  observe({
    # If default_naics (from the global default and/or the advanced tab) contains a detailed
    # (>3-digit) NAICS code, force the detailed list so that code is visible as an initial choice.
    # Otherwise DO NOT touch naics_digits_shown: leave the app_ui.R default or the user's own pick
    # in place. (The previous version reset it to the default on EVERY default_naics change, which
    # silently clobbered a manual choice.) This observe depends only on input$default_naics, so its
    # own updateRadioButtons() write to naics_digits_shown never re-triggers it.
    if (any(nchar(input$default_naics) > 3)) {
      updateRadioButtons(session = session, inputId = 'naics_digits_shown', selected = 'detailed')
    }
  })
  observeEvent(input$default_format1pager, {
    ## normalize like ejam2report() does (strip a leading dot, lowercase) so a user-supplied or
    ## mis-set ".pdf"/"PDF"/".html" still matches the "html"/"pdf" radio values instead of being
    ## silently rejected and falling back to HTML. as.character(NULL) -> character(0), which is
    ## handled by isTRUE(... %in% ...) == FALSE, so NULL/missing safely fall through to "html".
    norm_format1pager <- function(x) sub("^[.]", "", tolower(as.character(x)))
    selected_format <- norm_format1pager(input$default_format1pager)
    if (!isTRUE(selected_format %in% c("html", "pdf"))) {
      selected_format <- norm_format1pager(global_or_param("default_format1pager"))
    }
    if (!isTRUE(selected_format %in% c("html", "pdf"))) {
      selected_format <- "html"
    }
    shiny::updateRadioButtons(
      session = session,
      inputId = "fileextension",
      selected = selected_format
    )
  })

  # update ss_select_NAICS input options (since using server side and it starts as NULL to load faster) ###
  observeEvent(eventExpr = {
    #
    input$add_naics_subcategories
    input$naics_digits_shown
  },
  handlerExpr = {

    ## switch labels based on subcategory radio button

    if (input$add_naics_subcategories) {
      naics_choices <- setNames(naics_counts_filtered()$NAICS, naics_counts_filtered()$label_w_subs)
    } else{
      naics_choices <- setNames(naics_counts_filtered()$NAICS, naics_counts_filtered()$label_no_subs)
    }

    trydefault <- if (is.null(input$default_naics)) global_or_param("default_naics") else input$default_naics
    vals <- if (is.null(input$ss_select_naics)) trydefault else input$ss_select_naics
    ### update ss_select_NAICS input options ###
    updateSelectizeInput(session = session, inputId = 'ss_select_naics', # in site selection tab
                         ## use named list version, grouped by first two code numbers
                         choices = naics_choices, # need to keep formatting
                         selected = vals,
                         server = TRUE)
  })

  # update ss_select_SIC input options ###
  observe({
    updateSelectizeInput(session = session, inputId = 'default_sic', # in advanced tab
                         choices = SIC, # named list of >1,000 codes, like "5983 - Fuel oil dealers (620 sites)" is the name and "5983" is the value
                         selected = global_or_param("default_sic"),
                         server = TRUE)
  })
  observe({
    updateSelectizeInput(session = session, inputId = 'ss_select_sic', # in site selection tab
                         choices = SIC, # named list of >1,000 codes, like "5983 - Fuel oil dealers (620 sites)" is the name and "5983" is the value
                         selected = input$default_sic,
                         server = TRUE)
  })

  # update MACT input options in UI ###
  # observe({ ### already done in app_ui.R since not many choices so it loads faster than naics or sic
  #   updateSelectizeInput(session = session, inputId = 'default_mact', # in advanced tab
  #                        # choices =
  #                        selected = global_or_param("default_mact"),
  #                        server = TRUE)
  # })
  observe({ # NOTE IT USES select not selectize here
    updateSelectInput(session = session, inputId = 'ss_select_mact', # in site selection tab
                      choices = setNames(mact_table$subpart, mact_table$dropdown_label),
                      selected = input$default_mact
    )
  })
  #############################################################################  #

  # SELECT method of site selection: dropdown / upload / mapclick (radio button) ####
  #
  # The ss_choose_method radio can be set from several sources. PRECEDENCE (highest first):
  #   1. launch-URL params (?lat/?lon/?fips/?shape, #413) - set once at session init
  #   2. ejamapp() data params (sitepoints / shapefile / fips) - belt-and-suspenders in data_up_*
  #   3. advanced-tab "Site Selection Method" radio (input$default_ss_choose_method) - explicit user runtime choice
  #   4. static UI default (global_or_param("default_site_method")) baked into app_ui.R
  # All non-static writers go through set_site_method() so the writes live in one place. Once the
  # user explicitly picks a method at runtime (layer 3), site_method_user_override latches TRUE and
  # the lazy layer-2 belt-and-suspenders writes stop clobbering the user's choice. (You cannot
  # reference input$ from app_ui.R, so the static default is applied there and any later change is
  # applied server-side here via update*Input(); this replaces an older approach that re-rendered
  # the radio via output$ss_choose_method_ui.)
  site_method_user_override <- reactiveVal(FALSE)
  site_method_last_set <- reactiveVal(NULL)  # value set_site_method() last wrote -- lets us tell our own programmatic writes apart from a user click on the main radio
  set_site_method <- function(method, upload_submethod = NULL, source = "") {
    if (isTRUE(input$testing)) {
      message("set_site_method: ", method, if (!is.null(upload_submethod)) paste0("/", upload_submethod) else "", " (", source, ")")
    }
    site_method_last_set(method)  # record before the (async) update so the ss_choose_method observer ignores this programmatic change
    shiny::updateRadioButtons(session = session, inputId = "ss_choose_method", selected = method)
    if (!is.null(upload_submethod)) {
      shiny::updateSelectInput(session = session, inputId = "ss_choose_method_upload", selected = upload_submethod)
    }
  }
  # Latch the user-override on an explicit runtime method change via EITHER the advanced-tab radio
  # (input$default_ss_choose_method) OR the main radio (input$ss_choose_method). For the main radio we
  # must distinguish a real user click from our own set_site_method() writes, so we only latch when the
  # new value differs from the value set_site_method() last wrote.
  observeEvent(input$default_ss_choose_method, {
    site_method_user_override(TRUE)  # explicit user runtime choice (layer 3): protect it from layer-2 clobber
    set_site_method(input$default_ss_choose_method, source = "advanced-tab")
  }, ignoreInit = TRUE)
  observeEvent(input$ss_choose_method, {
    if (!identical(as.character(input$ss_choose_method), as.character(site_method_last_set()))) {
      site_method_user_override(TRUE)  # user changed the MAIN radio directly (not via set_site_method)
    }
  }, ignoreInit = TRUE)

  # keep track of currently used method of site selection (also see submitted_upload_method reactive)
  current_upload_method <- reactive({
    req(input$testing)
    if (input$testing) {
      cat('\nThe input$ss_choose_method is ', input$ss_choose_method, '\n')
      if (input$ss_choose_method == "dropdown") {cat(' and input$ss_choose_method_drop is ', input$ss_choose_method_drop, '\n')}
      if (input$ss_choose_method == "upload")   {cat(' and input$ss_choose_method_upload is ', input$ss_choose_method_upload, '\n')}
    }
    x <- switch(
      as.character(input$ss_choose_method),
      'dropdown' = switch(input$ss_choose_method_drop,
                          NAICS =          "NAICS",     # 'NAICS (industry name or code)'
                          EPA_PROGRAM =    "EPA_PROGRAM_sel", #  NOTE "EPA_PROGRAM_up" AND "EPA_PROGRAM_sel" both are converted to just "EPA_PROGRAM"
                          SIC =            "SIC" ,
                          MACT =           "MACT",
                          FIPS_PLACE =           "FIPS_PLACE"  # FROM fips picker. NOTE "FIPS_PLACE" and "FIPS" are kept distinct
      ),
      'upload'   = switch(input$ss_choose_method_upload,
                          SHP =              "SHP",
                          latlon =           "latlon",    # 'Location (lat/lon)',
                          #latlontypedin =   "latlontypedin",
                          EPA_PROGRAM =      "EPA_PROGRAM_up", #  NOTE "EPA_PROGRAM_up" AND "EPA_PROGRAM_sel" both are converted to just "EPA_PROGRAM"
                          FRS =              "FRS",       # 'FRS (facility ID)',
                          #ECHO =            "ECHO",      # 'ECHO Search Tools',
                          FIPS =             "FIPS"),
      'mapclick' = "mapclick"   # click on the map to specify lat/lon points (handled like uploaded latlon points)
    )
    if (input$testing) {
      cat(' reactive current_upload_method() now is ', x, '\n')
    }
    x
  })
  # reactive to keep track of data type used in last analysis
  submitted_upload_method <- reactiveVal(NULL)
  # observeEvent(input$bt_get_results, {
  #   submitted_upload_method(current_upload_method())
  # })

  observeEvent(input$show_data_preview,
               {
                 showModal( shiny::modalDialog(title = 'Selected location data', size = 'l', easyClose = TRUE,
                                               helpText('View or download data corresponding to your upload/selections.'),
                                               ## use download buttons for speed and handling larger data
                                               downloadButton('download_sites_before_analysis_csv', label = 'CSV', class = 'usa-button'),
                                               downloadButton('download_sites_before_analysis_xl', label = 'Excel', class = 'usa-button'),
                                               br(),br(),
                                               DT::DTOutput('print_test2_dt', width = '100%')))
               })
  #############################################################################  #

  ## HTML for alert for invalid sites
  #invalid_alert <- reactiveVal(NULL)

  invalid_alert <- reactiveValues('latlon' = 0, 'mapclick' = 0, 'NAICS' = 0, 'SIC' = 0, 'MACT' = 0,
                                  'FRS' = 0,
                                  'EPA_PROGRAM_up' = 0, 'EPA_PROGRAM_sel' = 0,
                                  'FIPS' = 0, 'FIPS_PLACE' = 0,
                                  'SHP' = 0)

  ## reactive: SHAPEFILES (from file upload, or ejamapp() param) ####

  num_valid_pts_uploaded <- reactiveValues('SHP' = 0)

  ## initialize SHP file extension error message
  error_message <- reactiveVal(NULL)

  ## initialize lat/lon upload error message (e.g. point cap exceeded)
  latlon_upload_error <- reactiveVal(NULL)

  #############################################################################  #
  ## Sites supplied via the launch URL (handoff from an external app like EJScreen) ####
  #
  # These reactiveVals hold a set of places provided at launch through the URL,
  # either as direct query params (?lat=&lon=, ?fips=, ?shape=<geojson>, ?radius=)
  # or via a token (?handoff=<token>) that the EJAM API resolves to the same kinds
  # of places. They mirror the ejamapp() parameters sitepoints/fips/shapefile but
  # are set per-session at runtime, so a deployed app can be opened pre-loaded.
  # data_up_tablepassed_latlon(), data_up_shp(), and data_up_fips() prefer these
  # over the global_or_param() defaults. See url_ejamapi() for the matching URL
  # vocabulary used by the EJAM API. Only one place-type is loaded per launch
  # (points, then FIPS, then polygons), matching the one-method-per-analysis model.
  url_sitepoints <- reactiveVal(NULL)
  url_shapefile  <- reactiveVal(NULL)
  url_fips       <- reactiveVal(NULL)
  url_radius     <- reactiveVal(NULL)  # launch-URL ?radius=/?buffer=; read at radius_now slider render time (below)
  # upload method the launch URL switched to, until the app has actually switched to it (see the
  # RADIUS SLIDER section): the slider is sized for this method meanwhile, not the default one
  url_upload_method <- reactiveVal(NULL)
  radius_slider_method <- reactive({url_upload_method() %||% current_upload_method()})

  # Launch-URL precedence helper (single home for layer-2 precedence). url_param(name) maps a
  # parameter name to its launch-URL reactiveVal -- the only URL-provided params are these three
  # typed place specs, so there is no generic per-name URL lookup. global_or_shinyparam_or_urlparam()
  # returns the launch-URL value when present, else the ejamapp()/global default: a launch-URL value
  # wins over the ejamapp/global default. Defined as closures here because the url_* reactiveVals are
  # local to this server function. Used instead of hand-written url_*() %||% global_or_param() chains
  # so the precedence is defined in one place.
  url_param <- function(name) {
    switch(name,
           sitepoints = url_sitepoints(),
           shapefile  = url_shapefile(),
           fips       = url_fips(),
           NULL)
  }
  global_or_shinyparam_or_urlparam <- function(name) {
    url_param(name) %||% global_or_param(name)
  }

  observe({
    search <- session$clientData$url_search
    if (is.null(search) || !nzchar(search)) {return(NULL)}
    q <- shiny::parseQueryString(search)

    ## Advanced Settings tab via launch URL, e.g. ?advanced=TRUE (?advanced=1/yes also work;
    ## show_advanced_settings is accepted as a synonym). This is a clean, per-visitor query
    ## param -- unlike ejamapp(default_show_advanced_settings=) which is fixed per deploy, and
    ## unlike Shiny's bookmark URLs which encode the whole input state. Updating the radio flows
    ## through the priority=10 observer above that shows/hides the tab; can_show_advanced_settings
    ## is also enabled so the tab can appear even on a public deploy (where it defaults off), and
    ## showTab() is called directly so it appears immediately without waiting for the input
    ## round-trip. An explicit false (?advanced=FALSE/0/no) hides it.
    adv <- q$advanced %||% q$show_advanced_settings
    if (!is.null(adv)) {
      # normalize to ONE lowercase value (repeated ?advanced= params can arrive as a
      # vector, which would make updateRadioButtons() error), then act ONLY on known
      # truthy/falsy spellings -- an unrecognized value (e.g. ?advanced=maybe) is
      # ignored and leaves the deploy defaults untouched, instead of being treated
      # as false. Explicit false also hideTab()s so hiding is immediate.
      adv <- tolower(trimws(as.character(adv)[[1]]))
      if (adv %in% c("1", "true", "t", "yes", "y")) {
        updateRadioButtons(session, inputId = "show_advanced_settings", selected = "TRUE")
        updateRadioButtons(session, inputId = "can_show_advanced_settings", selected = "TRUE")
        showTab(inputId = "all_tabs", target = "Advanced Settings")
      } else if (adv %in% c("0", "false", "f", "no", "n")) {
        updateRadioButtons(session, inputId = "show_advanced_settings", selected = "FALSE")
        hideTab(inputId = "all_tabs", target = "Advanced Settings")
      }
    }

    # base URL of the EJAM API that mints/resolves handoff tokens. Single source of
    # truth is in the DESCRIPTION file; read it via url_package("api"),
    # and if that is unavailable derive it from url_ejamapi()'s resolved base (its
    # /report? endpoint minus the path). Override via global_or_param("ejamapi_baseurl").
    # A usable base is a single non-NA, non-empty string; each fallback is tried only
    # if the previous left it unusable (NULL, character(0), NA, or ""). length()!=1 is
    # checked first so is.na()/nzchar() are never called on a zero-length value.
    apibase <- global_or_param("ejamapi_baseurl")
    if (length(apibase) != 1 || is.na(apibase) || !nzchar(apibase)) {
      apibase <- tryCatch(url_package("api"), error = function(e) NULL)
    }
    if (length(apibase) != 1 || is.na(apibase) || !nzchar(apibase)) {
      apibase <- tryCatch(sub("/report.*$", "", url_ejamapi()), error = function(e) NULL)
    }
    if (length(apibase) != 1 || is.na(apibase) || !nzchar(apibase)) {
      apibase <- ""   # API base unresolved -> the ?handoff= fetch below is skipped cleanly
    }

    # Normalize either a ?handoff= token or direct params into one spec.
    spec <- list()
    if (!is.null(q$handoff) && nzchar(q$handoff) && nzchar(apibase)) {
      tokenurl <- paste0(apibase, "/handoff/", utils::URLencode(q$handoff, reserved = TRUE))
      # Fetch with a short timeout so a slow/unreachable API can't hang app startup
      # (this runs on the Shiny server thread during session init).
      payload  <- tryCatch(
        jsonlite::fromJSON(httr2::resp_body_string(
          httr2::req_perform(httr2::req_timeout(httr2::request(tokenurl), 5))
        )),
        error = function(e) NULL
      )
      if (!is.null(payload) && is.null(payload$error)) {
        # The API serializes absent payload fields (an R NULL for sites/fips/shape/
        # radius) as JSON {}, which jsonlite::fromJSON() parses back as a zero-length
        # list, NOT NULL. Treat any zero-length field as absent so the checks below
        # see a clean NULL. Without this, a radius-less handoff (every FIPS/polygon
        # basket, and any point basket with no buffer) returns radius:{} -> an empty
        # list that reaches as.numeric() in the radius block and evaluates the if()
        # on a zero-length value, an unhandled error in this init observer that
        # crashes the whole session. length() of a real sites data.frame is its
        # column count (>0), so genuine payloads are preserved.
        payload <- lapply(payload, function(x) if (length(x) == 0) NULL else x)
        if (!is.null(payload$sites) && is.data.frame(payload$sites)) {
          spec$lat <- payload$sites$lat
          spec$lon <- payload$sites$lon
        }
        if (!is.null(payload$fips))   {spec$fips   <- as.character(payload$fips)}
        if (!is.null(payload$shape))  {
          # If the API already returned shape as GeoJSON text, use it as-is;
          # only re-serialize when it came back as a parsed object (avoid double-encoding).
          spec$shape <- if (is.character(payload$shape)) payload$shape else as.character(jsonlite::toJSON(payload$shape, auto_unbox = TRUE))
        }
        if (!is.null(payload$radius)) {spec$radius <- payload$radius}
      }
    } else {
      if (!is.null(q$lat) && !is.null(q$lon)) {
        spec$lat <- as.numeric(trimws(strsplit(q$lat, ",")[[1]]))
        spec$lon <- as.numeric(trimws(strsplit(q$lon, ",")[[1]]))
      }
      if (!is.null(q$fips)  && nzchar(q$fips))  {spec$fips  <- trimws(strsplit(q$fips, ",")[[1]])}
      if (!is.null(q$shape) && nzchar(q$shape)) {spec$shape <- q$shape}
      spec$radius <- q$radius %||% q$buffer
    }

    loaded <- FALSE
    ## POINTS (lat/lon) -- require matching counts so a mismatch (e.g. lat=33 with
    ## lon=-112,-114) is ignored rather than silently recycled into wrong points.
    if (!is.null(spec$lat) && !is.null(spec$lon) && length(spec$lat) == length(spec$lon)) {
      pts <- tryCatch(data.frame(lat = as.numeric(spec$lat), lon = as.numeric(spec$lon)),
                      error = function(e) NULL)
      if (!is.null(pts) && nrow(pts) > 0 && !anyNA(pts[, c("lat", "lon")])) {
        url_sitepoints(pts)
        set_site_method("upload", "latlon", source = "launch-URL")  # layer 1 (highest), init only
        url_upload_method("latlon")
        loaded <- TRUE
      }
    }
    ## FIPS (each code is a separate site)
    if (!loaded && !is.null(spec$fips) && length(spec$fips) > 0) {
      url_fips(as.character(spec$fips))
      # A FIPS handoff without a buffer means the selected areas themselves,
      # not the point-method default distance. An explicit buffer still wins.
      url_radius(0)
      set_site_method("upload", "FIPS", source = "launch-URL")  # layer 1 (highest), init only
      url_upload_method("FIPS")
      loaded <- TRUE
    }
    ## POLYGONS -- only inline GeoJSON text (the documented ?shape= contract).
    ## Guard so a non-GeoJSON value (a URL or local path) is NOT handed to
    ## shapefile_from_any(), which would otherwise try to read it.
    if (!loaded && !is.null(spec$shape)) {
      shape_txt <- trimws(as.character(spec$shape))
      # Must be an inline JSON object (starts with "{") AND carry a GeoJSON type tag.
      # The leading-"{" check defeats a crafted URL/path that merely *contains* the
      # type substring; [[:space:]] is the portable whitespace class (not \\s).
      looks_geojson <- grepl("^\\{", shape_txt) &&
        grepl("\"type\"[[:space:]]*:[[:space:]]*\"(FeatureCollection|Feature|Polygon|MultiPolygon)\"", shape_txt)
      shp <- if (looks_geojson) {
        tryCatch(shapefile_from_any(shape_txt, cleanit = FALSE, silentinteractive = TRUE), error = function(e) NULL)
      } else {NULL}
      if (!is.null(shp) && !inherits(shp, "try-error")) {
        # store the PARSED sf object (not the raw text) so data_up_shp() reuses it
        # instead of re-parsing the GeoJSON -- matters for the large-polygon handoff.
        # shapefile_from_any() fast-returns an sf object as-is, so data_up_shp() stays cheap.
        url_shapefile(shp)
        set_site_method("upload", "SHP", source = "launch-URL")  # layer 1 (highest), init only
        url_upload_method("SHP")
        loaded <- TRUE
      }
    }
    ## radius / buffer -- store in a reactiveVal that the radius_now slider reads at
    ## render time (see output$radius_slider_ui below). Do NOT updateSliderInput() here:
    ## radius_now is a renderUI slider, so a post-hoc update races the (re)render and is
    ## clobbered when the slider re-renders (e.g. after set_site_method() above changes
    ## the upload method). Reading url_radius() inside the renderUI makes setting it here
    ## re-render the slider with the launch value, which is reliable in both orderings.
    # 0 is a valid buffer for polygon/FIPS methods (minradius_shapefile is 0,
    # meaning analyze inside the boundary with no buffer); the slider renderUI
    # clamps the value into the current method's [min, max], so e.g. 0 becomes
    # the point-method minimum when points were supplied. Negatives are ignored.
    # length(radval) == 1 guard: any absent/empty/multi-value radius (as.numeric()
    # of NULL or an empty list is numeric(0)) is skipped rather than evaluated by
    # the if(), which would error on a zero-length condition and crash session init.
    radval <- suppressWarnings(as.numeric(spec$radius))
    if (length(radval) == 1 && !is.na(radval) && radval >= 0) url_radius(radval)
  }, priority = 1000)

  data_up_shp <- reactive({

    if (is.null(input$ss_upload_shp)) {
      ## no uploaded file, so check if shape was provided via launch URL or as parameter in ejamapp()
      xshp <- global_or_shinyparam_or_urlparam("shapefile")
      if (is.null(xshp) || length(xshp) == 0) {
        if (input$testing) {cat("no shp uploaded, no shp provided in ejamapp(), so should stop here\n")}
        req(FALSE, cancelOutput = TRUE)
        if (input$testing) {cat("should not be here\n")}
      } else {
        #   ###################################### #
        # if the file or object (spatial data.frame) was provided as shapefile param in ejamapp()
        if (input$testing) {cat("trying to read shapefile parameter\n")}
        shp <- try( shapefile_from_any(xshp, cleanit = FALSE, silentinteractive=TRUE), silent = !isTRUE(input$testing))
        if (is.null(shp) || inherits(shp, "try-error")) {
          cat("shapefile_from_any() cannot read specified shp parameter \n")
          req(FALSE, cancelOutput = TRUE)
        }
        ## if user provided ejamapp(shapefile=xyz) but did not set the method defaults also, reflect
        ## it in the radio (layer 2) -- but never override an explicit runtime method choice (layer 3).
        if (!site_method_user_override()) {set_site_method("upload", "SHP", source = "ejamapp(shapefile=)")}
      }
    } else {
      #   ###################################### #
      # if the file was uploaded via web app button
      req(input$ss_upload_shp)
      if (input$testing) {cat("trying to read file uploaded to web app \n")}
      infiles <- input$ss_upload_shp$datapath # get path and temp (not original) filename of the uploaded file
      print(infiles)
      infile_ext <- tools::file_ext(infiles)
      # required_extensions <- c('shp', 'shx', 'dbf', 'prj', 'json')
      # valid_zip <- 'zip'
      # has_required_files <- all(required_extensions %in% infile_ext) || any(infile_ext == valid_zip)
      allowed_extensions <- global_or_param("default_shp_oktypes_1") # c("zip", "gdb", "geojson", "json", "kml", "shp") # see shapefile_from_any()
      if (all(infile_ext %in% allowed_extensions)) {
        error_message(NULL)
        disable_buttons[['SHP']] <- FALSE
      } else {
        # note error_message() is a reactive used just to show certain err msgs in UI (and in console/serverlog)
        error_message(paste("Not an allowed file type. Must be one of these:", paste(allowed_extensions, collapse = ", ")))
        disable_buttons[['SHP']] <- TRUE
      }
      shp <- shapefile_from_any(infiles, cleanit = FALSE, inputname = input$ss_upload_shp$name, silentinteractive=TRUE)
      # note that shapefile_from_any() returns some info in attributes of the returned object, like error messages and counts of valid points, which we will use below to show messages in the app and disable the start button if needed
    }
    #   ###################################### #
    # do the rest whether it was uploaded or came via ejamapp()

    ## shapefile_from_any() runs shapefix(), which inspects the geometry and reports what it
    ## found via attributes on the returned object - including a point-geometry upload, which
    ## this option does not accept (points-with-buffers is the latlon upload option instead).
    ## The rule itself lives in shapefix() only; see ?shapefix and issue #550.
    ##
    ## Order matters here: shiny::validate() halts this reactive, so anything that must take
    ## effect on a rejected upload has to be set BEFORE the validate() call, not after it.
    if (!is.null(attr(shp, "num_valid_pts_uploaded_SHP"))) {num_valid_pts_uploaded[['SHP']] <- attr(shp, "num_valid_pts_uploaded_SHP")}
    if (!is.null(attr(shp, "invalid_alert_SHP")))          {invalid_alert[['SHP']]          <- attr(shp, "invalid_alert_SHP")}
    if (!is.null(attr(shp, "validate_errmsg"))) {
      disable_buttons[['SHP']] <- TRUE # Start button disabled, and must stay disabled
      cat(attr(shp, "validate_errmsg"), "\n") # for console / server log
      shiny::validate( attr(shp, "validate_errmsg") )
    }
    if (!is.null(attr(shp, "disable_buttons_SHP")))        {disable_buttons[['SHP']]        <- attr(shp, "disable_buttons_SHP")}
    if ("sf" %in% class(shp)) {
      disable_buttons[['SHP']] <- FALSE # Start button enabled
    }
    cat("COUNT OF SITES BY SHAPEFILE: ", NROW(shp), "\n")
    cat("COUNT OF VALID SITES BY SHAPEFILE: ", attr(shp, "num_valid_pts_uploaded_SHP"), "\n")
    shp
  }) # END OF SHAPEFILE UPLOAD
  #   ###################################### #
  ## show error message in UI (and console/logs) when any SHP file extensions are missing/invalid
  ## (not clear why this was done like this instead of just using validate() as for other error messages)
  output$error_message <- renderText({
    if (!is.null(error_message())) {
      cat(error_message(), "\n") # for console / server log
      error_message()
    }
  })
  ## show error message in UI when lat/lon upload exceeds the point cap
  output$latlon_upload_error <- renderText({
    if (!is.null(latlon_upload_error())) {
      cat(latlon_upload_error(), "\n") # for console / server log
      latlon_upload_error()
    }
  })
  #############################################################################  #

  ### *** note: repeated file reading code below could be replaced by  sitepoints_from_any() ####
  #### #
  ## this part could be replaced each time it happens, by the function sitepoints_from_any, like this:
  # sitepoints <- data.table(
  #   REGISTRY_ID = sitepoints$REGISTRY_ID,
  #   sitepoints_from_any(sitepoints, invalid_msg_table = TRUE)
  # )
  # 'bad lat/lon coordinates'
  # sitepoints$invalid_msg[sitepoints$REGISTRY_ID == 'NA'] <- 'bad REGISTRY_ID'
  ###
  ###  which does latlon_infer() and latlon_as.numeric() and latlon_is.valid() and adds ejam_uniq_id
  ###  and returns data.table of lat,lon,valid,invalid_msg,ejam_uniq_id
  ###  but does not note bad REGISTRY_ID, and returns blank not NA for invalid_msg if OK,
  ###  and says "latlon missing" not "bad lat/lon coordinates"

  #############################################################################  #   #############################################################################  #
  #############################################################################  #   #############################################################################  #

  ## reactive: latlon (typed in on-screen via MODULE) ####
  ## see also  EJAM/R/mod_dataentry_EXAMPLE.R

  ## -------------------  DISABLED UNTIL FINISHED/FIXED  *** -------------------  ##
  ##
  ####      IDEA IS TO LET USER TYPE FROM SCRATCH LAT LONS, AND
  ####      ALSO MAYBE EDIT LATLONS ALREADY UPLOADED FROM A FILE
  # #
  # # Use a default initial template of lat lon values table ready for user to type into
  # # and then the module updates that reactive_data1 object as the user types
  # latlon_template <- data.table(lat = 0, lon = 0, sitenumber = 1, sitename = "")
  # reactive_data1 <-  reactiveVal(latlon_template)
  # ## or... try something like this:   Try to pass to module as param the last uploaded pts() ?
  # observe(
  #   # if data_up_latlon() gets updated, then also update this reactive for use in the edited module
  #   reactive_data1(data_up_latlon())
  # )
  #
  # MODULE_SERVER_latlontypedin(id = "pts_entry_table1", reactdat = reactive_data1) # pass points table that is reactive_data1(), but must pass it with NO parens
  #
  ## If a module needs to use any reactive expressions, the outer function should take the reactive expression as a parameter.
  ## If a module needs to access an input that isn’t part of the module, the
  ##   containing app should pass the input value wrapped in a reactive expression (i.e. reactive(...)):
  ##   myModule("myModule1", reactive(input$checkbox1))
  ## If a module wants to return reactive expressions to the calling app, then return a list of reactive expressions from the function.
  #
  # #   )
  # # }) %>%
  # #   bindEvent(input$latlontypedin_submit_button) # (updates only when the "Done entering points" button is pressed)
  #
  #   data_typedin_latlon <- reactive({
  #     #   ## wait for typed in data to be submitted, then return cleaned lat lon table data.frame, as data_typedin_latlon() which eventually becomes data_uploaded()
  #       req(reactive_data1() )
  #     ext <- reactive_data1()  # NEED TO TEST THAT THIS IS ACTUALLY THE USER-EDITED OUTPUT OF THE MODULE   # ss_typedin_latlon()
  #     #   # ext <- data.frame( sitenumber = 1, lat = 0, lon = 0) # dummy data for testing
  #     ###   # another approach, not used:   # ext <- DataEditR::data_edit(latlon_template)
  #     cat("COUNT OF ROWS IN TYPED IN DATA: ", NROW(ext),"\n")
  #     ## Validate the lat lon values. If column names are found in lat/long alias comparison, clean and return the table of lat lon values
  #     if (any(tolower(colnames(ext)) %in% lat_alias) & any(tolower(colnames(ext)) %in% lon_alias)) {
  #       sitepoints <- ext %>%
  #         EJAM::latlon_df_clean() #%>%   # This does latlon_infer() and latlon_as.numeric() and latlon_is.valid()
  # cat("COUNT OF SITES BY LATLON TYPED IN after latlon_df_clean -- VALID LAT/LON POINTS IN TYPED IN DATA: ", NROW(sitepoints),"\n")
  #       sitepoints
  #       # returns it here, as the last thing in the reactive
  #     } else {
  #       # warn zero places
  #       ## if not matched, show this message instead
  #       shiny::validate('No lat lon coordinate columns found.')
  #     }
  #   })
  #############################################################################  #   #############################################################################  #
  #############################################################################  #   #############################################################################  #

  #############################################################################  #
  ## reactive: latlon (from table passed to ejamapp() as param) ####

  # But note this approach does not allow one to bookmark sitepoints as an input$

  data_up_tablepassed_latlon <- reactive({

    sitepoints <- NULL # since never set in global_defaults_*.R, only exists if at all via  get_golem_options()
    sitepoints <- global_or_shinyparam_or_urlparam("sitepoints") # launch-URL points take precedence over ejamapp() param
    req(sitepoints)

    ################################# #
    prepare_table_from_ejamapp <- function(sitepoints, input_max_pts_upload, input_testing) {

      # handle R object or filepath
      sitepoints <- try(sitepoints_from_anything(sitepoints))
      if (inherits(sitepoints, "try-error")) {
        if (input_testing) {cat("Error reading sitepoints from ejamapp() parameter \n")}
        return(NULL)
      }
      if (all(sitepoints %in% 0) || is.null(sitepoints) || NROW(sitepoints) %in% 0 || !is.data.frame(sitepoints)) {
        return(NULL)
      }
      if (NROW(sitepoints) > input_max_pts_upload) {
        if (input_testing) {cat("ROW COUNT TOO HIGH IN FILE THAT SHOULD provide lat lon: ", NROW(sitepoints), "\n")}
        return(NULL)
      }
      if (input_testing) {cat("ROW COUNT IN FILE THAT SHOULD provide lat lon: ", NROW(sitepoints), "\n")}
      ## if column names are found in lat/long alias comparison, process
      if (any(tolower(colnames(sitepoints)) %in% lat_alias) & any(tolower(colnames(sitepoints)) %in% lon_alias)) {
        sitepoints <- data.table::setDT(data.table::copy(sitepoints))
        sitepoints[, ejam_uniq_id := .I]
        data.table::setcolorder(sitepoints, 'ejam_uniq_id')
        sitepoints <- sitepoints %>%
          latlon_df_clean() #%>%   # This does latlon_infer() and latlon_as.numeric() and latlon_is.valid()
        sitepoints$invalid_msg <- NA
        sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'
        cat("COUNT OF SITES BY LATLON via ejamapp() after latlon_df_clean(): ", NROW(sitepoints), "\n")
        return(sitepoints)
      } else {
        if (input_testing) {cat("No coordinate columns found.\n")}
        return(NULL)
      }
    }
    ################################# #

    sitepoints <- prepare_table_from_ejamapp(sitepoints, input_max_pts_upload = input$max_pts_upload, input_testing = input$testing)
    req(sitepoints, cancelOutput = TRUE) # stop if failed for any reason
    # ok, so allow Start button

    disable_buttons[['latlon']] <- FALSE

    sitepoints
  })

  #############################################################################  #
  ## reactive: latlon (from file upload) ####

  data_up_latlon <- reactive({

    if (is.null(input$ss_upload_latlon)) {
      # if nothing uploaded, check if latlon passed as parameter to ejamapp() in the form of "sitepoints" object
      xsitepoints <- data_up_tablepassed_latlon()
      if (!is.null(xsitepoints)) {
        ## if user provided ejamapp(sitepoints=xyz) but did not set these also, they will not see their upload ready to run:
        ## default_site_method = "upload"  --  input$default_ss_choose_method
        ## default_selected_type_of_site_upload = "latlon"  --  input$ss_choose_method_upload
        ## reflect the ejamapp(sitepoints=) param in the radio (layer 2), but don't override an
        ## explicit runtime method choice (layer 3).
        if (!site_method_user_override()) {set_site_method("upload", "latlon", source = "ejamapp(sitepoints=)")}
        xsitepoints
      }
    } else {

      ## now the file has been uploaded since !is.null
      # req(input$ss_upload_latlon)

      ## if acceptable file type, read in; if not, send warning text
      input_file_path <- input$ss_upload_latlon$datapath
      latlon_upload_error(NULL)             # clear any previous upload error before parsing this upload
      # ideally would quickly check file size here before actually trying to read the entire file in case it is > cap.

      ## this part could be replaced each time it happens, by the function sitepoints_from_any

      sitepoints <- as.data.table(read_csv_or_xl(fname = input_file_path))

      # DO NOT USE THE UPLOAD IF IT HAS MORE THAN MAX POINTS ALLOWED FOR UPLOAD
      #
      if (NROW(sitepoints) > input$max_pts_upload) {

        cat("ROW COUNT TOO HIGH IN FILE THAT SHOULD provide lat lon: ", NROW(sitepoints), "\n")

        errmsg    = paste0('Too many points: your file has ',
                           prettyNum(NROW(sitepoints), big.mark = ','),
                           ' rows, but the maximum allowed upload is ',
                           prettyNum(input$max_pts_upload, big.mark = ','),
                           ' points. Please upload a smaller file.')
        placetype = 'latlon'

        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
        disable_buttons[[placetype]] <- TRUE
        latlon_upload_error(errmsg)           # show visible error message in UI
        shiny::validate(errmsg)

      } else {
        if (input$testing) {cat("ROW COUNT IN FILE THAT SHOULD provide lat lon: ", NROW(sitepoints), "\n")}
        ## if column names are found in lat/long alias comparison, process
        if (any(tolower(colnames(sitepoints)) %in% lat_alias) & any(tolower(colnames(sitepoints)) %in% lon_alias)) {
          sitepoints[, ejam_uniq_id := .I]
          data.table::setcolorder(sitepoints, 'ejam_uniq_id')
          sitepoints <- sitepoints %>%
            latlon_df_clean(invalid_msg_table = TRUE) #%>%   # This does latlon_infer() and latlon_as.numeric() and latlon_is.valid()
          sitepoints$invalid_msg <- NA
          sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'
          cat("COUNT OF SITES BY LATLON UPLOADED after latlon_df_clean(): ", NROW(sitepoints), "\n")
          disable_buttons[['latlon']] <- FALSE
          #print(sum(sitepoints$valid))
          invalid_alert[['latlon']] <- sum(!sitepoints$valid)
          sitepoints
        } else {

          errmsg    = 'No coordinate columns found.'
          placetype = 'latlon'

          invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
          an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
          disable_buttons[[placetype]] <- TRUE
          shiny::validate(errmsg)
        }
      }
    }
  })

  #############################################################################  #
  ## reactive: lat/lon points the user clicked on the map (mapclick method) ####
  ##
  ## The reusable map-click module (R/MODULE_latlon_from_map_click.R) accumulates the points:
  ## it appends a point on each map click, removes the point whose marker is clicked, and empties
  ## the list when "Clear all points" is pressed. render_map = FALSE because this app already owns
  ## the leaflet map (an_leaf_map) - the module is used only as the point accumulator.
  mapclick_points <- reactiveVal(data.frame(lat = numeric(0), lon = numeric(0)))

  MODULE_SERVER_latlon_from_map_click(
    id           = "mapclick",
    reactdat     = mapclick_points,
    add_click    = reactive(input$an_leaf_map_click),         # click empty map -> add a point
    remove_click = reactive(input$an_leaf_map_marker_click),  # click a point's marker -> remove it
    clear        = reactive(input$mapclick_clear),            # "Clear all points" button
    render_map   = FALSE,
    # only accumulate/remove points while the click-on-map method is selected - an_leaf_map is shared
    # by all methods, so without this a click in (e.g.) latlon mode would add hidden mapclick points.
    enabled      = reactive(isTRUE(current_upload_method() == 'mapclick'))
  )

  ## cap the number of clicked points at input$max_pts_click (advanced tab; default_max_pts_click).
  ## When a click would push past the cap, drop that newest click and notify - keeps drawing and
  ## analysis bounded so a user cannot hang the app by clicking a very large number of points.
  observeEvent(mapclick_points(), {
    pts <- mapclick_points()
    cap <- suppressWarnings(as.numeric(input$max_pts_click))
    if (length(cap) != 1 || is.na(cap) || cap < 1) {cap <- as.numeric(global_or_param("default_max_pts_click"))}
    maxcap <- suppressWarnings(as.numeric(global_or_param("maxmax_pts_click")))
    if (length(maxcap) == 1 && !is.na(maxcap) && cap > maxcap) {cap <- maxcap}
    if (!is.null(pts) && NROW(pts) > cap) {
      mapclick_points(pts[seq_len(cap), , drop = FALSE])  # keep the first cap points; drop the newest (over-cap) click
      showNotification(
        paste0("Maximum ", cap, " points by clicking the map. Additional clicks are ignored."),
        type = "warning", duration = 3, session = session
      )
    }
  }, ignoreInit = TRUE)

  ## clean the clicked points into the same shape data_up_latlon() produces, so the rest of the app
  ## (map circles, "Review selected sites", run, downloads) treats them exactly like uploaded lat/lon.
  data_up_mapclick <- reactive({
    pts <- mapclick_points()
    if (is.null(pts) || NROW(pts) == 0) {
      disable_buttons[['mapclick']] <- TRUE  # nothing selected yet -> keep Run disabled / preview hidden
      an_map_text_pts[['mapclick']] <- NULL
      invalid_alert[['mapclick']]   <- 0
      return(NULL)
    }
    sitepoints <- as.data.table(data.frame(lat = pts$lat, lon = pts$lon))
    sitepoints[, ejam_uniq_id := .I]
    data.table::setcolorder(sitepoints, 'ejam_uniq_id')
    sitepoints <- sitepoints %>%
      latlon_df_clean(invalid_msg_table = TRUE) # latlon_infer() + latlon_as.numeric() + latlon_is.valid()
    sitepoints$invalid_msg <- NA
    sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'
    disable_buttons[['mapclick']] <- FALSE
    invalid_alert[['mapclick']]   <- sum(!sitepoints$valid)
    sitepoints
  })

  #############################################################################  #
  ## reactive: latlon by FRS registry IDs (from file upload) ####

  data_up_frs <- reactive({

    ## wait for file to be uploaded
    req(input$ss_upload_frs)
    placetype = 'FRS'

    input_file_path <- input$ss_upload_frs$datapath
    ## if acceptable file type, read in; if not, send warning text
    read_frs <- as.data.table(read_csv_or_xl(fname = input_file_path))
    # returns a data.frame
    if (input$testing) {cat("ROW COUNT IN FILE THAT SHOULD provide FRS REGISTRY_ID: ", NROW(read_frs), "\n")}

    if (frs_is_valid(read_frs)) {

      if ("regid" %in% colnames(read_frs) && !("REGISTRY_ID" %in% colnames(read_frs))) {
        colnames(read_frs) <- gsub("regid", "REGISTRY_ID", colnames(read_frs))
      }
      #converts registry id to character if not already in that class ( frs registry ids are character)
      if (('REGISTRY_ID' %in% colnames(read_frs)) && !is.character(read_frs$REGISTRY_ID)) {
        read_frs$REGISTRY_ID = as.character(read_frs$REGISTRY_ID)
      }

      ## this part could be replaced each time it happens, by the function sitepoints_from_any

      # convert registry ids to latlon coordinates
      # latlon_from_regid()  could be used instead?
      sitepoints <- dplyr::left_join(read_frs, frs_from_regid(read_frs$REGISTRY_ID))

      ##  >this part could be replaced each time it happens, by the function sitepoints_from_any
      data.table::setDT(sitepoints)
      sitepoints[, ejam_uniq_id := .I]
      data.table::setcolorder(sitepoints, 'ejam_uniq_id')
      sitepoints[, valid := !(REGISTRY_ID == 'NA' | is.na(lon) | is.na(lat))]
      sitepoints$invalid_msg <- NA
      sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'
      sitepoints$invalid_msg[sitepoints$REGISTRY_ID == 'NA'] <- 'bad REGISTRY_ID'
      #### #
      # dont need to check and warn if zero valid latlon (e.g., none of the registry ids recognized should ever have missing or invalid lat/lon)
      sitepoints

    } else {

      errmsg    = 'Records with invalid Registry IDs'

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      return(shiny::validate(errmsg))

    }
    ## return merged dataset
    cat("COUNT OF SITES BY FRS frs_is_valid() looking for REGISTRY_ID: ", NROW(sitepoints), "\n")
    disable_buttons[[placetype]] <- FALSE
    invalid_alert[[placetype]] <- sitepoints[valid == F, .N]
    sitepoints
  })

  #############################################################################  #
  ## reactive: latlon by NAICS (selected from list) ####

  data_up_naics <- reactive({

    placetype = 'NAICS'
    naics_user_picked_from_list <- unique(as.character(input$ss_select_naics))
    naics_user_picked_from_list <- naics_user_picked_from_list[
      !is.na(naics_user_picked_from_list) & nzchar(naics_user_picked_from_list)
    ]
    add_naics_subcategories <- input$add_naics_subcategories

    # check for non empty NAICS inputs
    #  naics_is.valid() could be used here too but if picked from valid list all should be valid (unlike if using uploaded info)
    if (length(naics_user_picked_from_list) > 0) {

      inputnaics <- naics_user_picked_from_list
      cat("selected NAICS:  ")
      cat(paste0(inputnaics, collapse = ", "), "\n")

      #   2. GET FACILITY LAT/LON INFO FROM NAICS CODES

      sitepoints <- frs_from_naics(inputnaics, childrenForNAICS = add_naics_subcategories)[, .(lat,lon,REGISTRY_ID,PRIMARY_NAME,NAICS)]
      ## this part could be replaced each time it happens, by the function sitepoints_from_any
      sitepoints[, ejam_uniq_id := .I]
      data.table::setcolorder(sitepoints, 'ejam_uniq_id')

      if (rlang::is_empty(sitepoints) || nrow(sitepoints) == 0) {

        errmsg    = 'No valid locations found under this NAICS code.'

        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)

      } else
        if (NROW(sitepoints) > input$max_pts_select) {

          cat("ROW COUNT TOO HIGH from selected NAICS code(s): ", NROW(sitepoints), "\n")

          errmsg    = paste0('Max allowed selection of points is ', as.character(input$max_pts_select))

          invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
          an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
          disable_buttons[[placetype]] <- TRUE
          shiny::validate(errmsg)
        }
    } else {

      errmsg    = 'No NAICS category selected.'
      cat("selected NAICS: none\n")
      cat("COUNT OF SITES BY NAICS SELECTED, from frs_from_naics: 0\n")
      cat("COUNT OF SITES BY NAICS SELECTED, after latlon_df_clean with valid lat/lon: 0\n")

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
    }

    cat("COUNT OF SITES BY NAICS SELECTED, from frs_from_naics: ", NROW(sitepoints), "\n")
    sitepoints <- sitepoints %>% latlon_df_clean(invalid_msg_table = T)
    sitepoints$invalid_msg <- NA
    sitepoints$invalid_msg[is.na(sitepoints$NAICS)] <- 'bad NAICS Code'
    sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'
    cat("COUNT OF SITES BY NAICS SELECTED, after latlon_df_clean with valid lat/lon: ",
        sum(!is.na(sitepoints$lon) & !is.na(sitepoints$lat), na.rm = T), "\n")
    disable_buttons[[placetype]] <- FALSE
    invalid_alert[[placetype]] <- sitepoints[valid == F, .N]
    sitepoints
  })
  #############################################################################  #
  ## reactive: latlon by EPA Program IDs (from file upload) ####

  data_up_epa_program_up <- reactive({

    ## wait for file to be uploaded
    req(isTruthy(input$ss_upload_program))
    req(input$ss_upload_program)
    placetype <- 'EPA_PROGRAM_up'
    ## check if file extension is appropriate
    input_file_path <- input$ss_upload_program$datapath
    ## if acceptable file type, read in; if not, send warning text

    read_pgm <- as.data.table(read_csv_or_xl(fname = input_file_path))
    names(read_pgm) <- tolower(names(read_pgm))

    # returns a data.frame
    cat("ROW COUNT IN file that should have program, pgm_sys_id: ", NROW(read_pgm), "\n")
    ## error if no columns provided
    if (!any(c('program','pgm_sys_id') %in% colnames(read_pgm))) {

      errmsg    = 'Please add a file with at least these two columns: program, pgm_sys_id \n and possibly these columns as well: registry_id, lat, lon'
      # placetype = 'EPA_PROGRAM_up'

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
    }

    ## convert pgm_sys_id and registry_id columns to character before joining
    if (('pgm_sys_id' %in% colnames(read_pgm)) & !is.character(read_pgm$pgm_sys_id)) {
      read_pgm$pgm_sys_id = as.character(read_pgm$pgm_sys_id)
    }
    if (('registry_id' %in% colnames(read_pgm)) & !is.character(read_pgm$registry_id)) {
      read_pgm$registry_id = as.character(read_pgm$registry_id)
    }
    ## add check for program and pgm_sys_id
    cnames <- intersect(colnames(read_pgm), c('program','pgm_sys_id'))
    if (length(cnames) > 0) {
      cat("uploaded program and pgm_sys_id:  \n")
      print(unique(read_pgm[, ..cnames]))
    }
    ## look for program in list from unique(frs_by_programid$program)

    if (!exists("frs_by_programid")) dataload_dynamic("frs_by_programid")

    ## if any of these columns already exist, join by all of them
    if (any(c('registry_id','lat','lon') %in% colnames(read_pgm))) {
      pgm_out <- dplyr::left_join(
        read_pgm, frs_by_programid#,
        #by = c("program", "pgm_sys_id")
      )
    } else {
      pgm_out <- dplyr::left_join(
        read_pgm, frs_by_programid,
        by = c("program", "pgm_sys_id")
      )
    }

    ## this part could be replaced each time it happens, by the function sitepoints_from_any

    pgm_out[, ejam_uniq_id := .I]
    data.table::setcolorder(pgm_out, 'ejam_uniq_id')

    ## clean so that any invalid latlons become NA
    pgm_out <- pgm_out %>%
      latlon_df_clean(invalid_msg_table = T)

    pgm_out$invalid_msg <- NA
    pgm_out$invalid_msg[pgm_out$REGISTRY_ID == 'NA'] <- 'bad REGISTRY_ID'
    pgm_out$invalid_msg[is.na(pgm_out$lon) | is.na(pgm_out$lat)] <- 'bad lat/lon coordinates'

    ## return output dataset
    cat("COUNT OF SITES BY PROGRAM ID: ", NROW(pgm_out), "\n")
    disable_buttons[[placetype]] <- FALSE
    invalid_alert[[placetype]] <- pgm_out[valid == F, .N]
    pgm_out
  })
  #############################################################################  #
  ## reactive: latlon by EPA Program IDs (selected from list) ####

  data_up_epa_program_sel <- reactive({

    if (!exists("frs_by_programid")) dataload_dynamic("frs_by_programid")

    #if (input$ss_choose_method_drop == 'EPA_PROGRAM') {
    req(isTruthy(input$ss_select_program))

    placetype = 'EPA_PROGRAM_sel'
    ## filter frs_by_programid to currently selected program
    pgm_out <- frs_by_programid[ program == input$ss_select_program]
    cat("selected program category:  ")
    cat(paste0(unique(input$ss_select_program), collapse = ", "), "\n")

    if (nrow(pgm_out) > 0) {

      if (NROW(pgm_out) > input$max_pts_select) {

        cat("ROW COUNT TOO HIGH from selected EPA program(s): ", NROW(pgm_out), "\n")

        errmsg    = paste0('Max allowed selection of points is ', as.character(input$max_pts_select))
        placetype = 'EPA_PROGRAM_sel'

        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)
      }

      ## this part could be replaced each time it happens, by the function sitepoints_from_any

      pgm_out[, ejam_uniq_id := .I]
      data.table::setcolorder(pgm_out, 'ejam_uniq_id')
      ## clean so that any invalid latlons become NA
      pgm_out <- pgm_out %>%
        latlon_df_clean(invalid_msg_table = T)
      pgm_out$invalid_msg <- NA
      pgm_out$invalid_msg[pgm_out$REGISTRY_ID == 'NA'] <- 'bad REGISTRY_ID'
      pgm_out$invalid_msg[is.na(pgm_out$lon) | is.na(pgm_out$lat)] <- 'bad lat/lon coordinates'
      #}
      ## return output dataset
      cat("COUNT OF SITES BY PROGRAM ID: ", NROW(pgm_out), "\n")
      disable_buttons[[placetype]] <- FALSE
      invalid_alert[[placetype]] <- pgm_out[valid == F, .N]
      pgm_out
    } else {

      errmsg    = 'No valid locations found under this EPA program.'

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
    }
  })

  #############################################################################  #
  ## reactive: latlon by SIC (selected from list) ####

  data_up_sic <- reactive({

    placetype = 'SIC'
    add_sic_subcategories <- FALSE #input$add_naics_subcategories
    inputsic <- unique(as.character(input$ss_select_sic))
    inputsic <- inputsic[!is.na(inputsic) & nzchar(inputsic)]

    # check SIC inputs
    if (length(inputsic) > 0) {

      cat("selected SIC:  ")
      cat(paste0(inputsic, collapse = ", "), "\n")

      #   2. GET FACILITY LAT/LON INFO FROM SIC CODES

      sitepoints <- frs_from_sic(inputsic, children = add_sic_subcategories)[, .(lat,lon,REGISTRY_ID,PRIMARY_NAME,SIC)] # xxx
      ## this part could be replaced each time it happens, by the function sitepoints_from_any
      sitepoints[, `:=`(ejam_uniq_id = .I,
                        valid = !is.na(lon) & !is.na(lat))]
      data.table::setcolorder(sitepoints, 'ejam_uniq_id')
      sitepoints$invalid_msg <- NA
      sitepoints$invalid_msg[is.na(sitepoints$SIC)] <- 'bad SIC Code'
      sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'

      if (rlang::is_empty(sitepoints) || nrow(sitepoints) == 0) {

        errmsg    = 'No valid locations found under this SIC code.'
        cat(errmsg, "\n")

        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)

      }  else if (NROW(sitepoints) > input$max_pts_select) {

        errmsg    = paste0('Max allowed selection of points is ', as.character(input$max_pts_select))
        cat("ROW COUNT TOO HIGH from selected SIC code(s): ", NROW(sitepoints), "\n")

        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)
      }

      # } else {

      # sitepoints <- frs_from_sic(inputsic, children = add_sic_subcategories)[, .(lat,lon,REGISTRY_ID,PRIMARY_NAME,SIC)] # xxx
      #
      # ## this part could be replaced each time it happens, by the function sitepoints_from_any
      #
      # sitepoints[, `:=`(ejam_uniq_id = .I,
      #                   valid = !is.na(lon) & !is.na(lat))]
      # data.table::setcolorder(sitepoints, 'ejam_uniq_id')
      # sitepoints$invalid_msg <- NA
      # sitepoints$invalid_msg[is.na(sitepoints$SIC)] <- 'bad SIC Code'
      # sitepoints$invalid_msg[is.na(sitepoints$lon) | is.na(sitepoints$lat)] <- 'bad lat/lon coordinates'
      # #invalid_alert[[placetype]] <- sitepoints[valid == F, .N]

      # }
    } else {
      errmsg    = 'No SIC category selected.'
      cat("selected SIC: none\n")
      cat("COUNT OF SITES BY SIC: 0\n")
      cat("COUNT OF SITES BY SIC with lat lon values: 0\n")

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
    }
    showNotification('Points submitted successfully!', duration = 1)
    cat("COUNT OF SITES BY SIC: ", NROW(sitepoints), "\n")
    cat("COUNT OF SITES BY SIC with lat lon values: ", sum(sitepoints$valid, na.rm = T), "\n")
    ## assign final value to data_up_sic reactive variable
    disable_buttons[['SIC']] <- FALSE
    invalid_alert[[placetype]] <- sitepoints[valid == F, .N]
    return(sitepoints)
  })
  ################################################################################### #

  ## reactive: places by FIPS (selected from list) via module fipspicker ####

  # data_fips_place() is a reactive reactiveVal() sort of like the reactive() data_up_fips().
  #  It is updated by an observer only when input$fipspicker_done_button is clicked, not in response to any uploaded file.
  #  It gets its value from a shiny module's output, not a pulldown menu in the main app.
  #  So unlike data_up_fips() that updates based on file upload button input$ss_upload_fips,
  #  or that input$ that updates based on dropdown menu selections,
  #  data_fips_place does not need an upload button nor an input$ that stores dropdown menu selections like NAICS etc. uses.

  data_fips_place <- reactiveVal()

  # fips_dt_react() as returned from the module happens to be a reactive
  fips_dt_react <- fipspicker_module_server(id = "pickermoduleid",
                                            testing_this_module = FALSE,
                                            reactdat = reactive("") # can pass reactive param
  )

  observe({ # only when Done button clicked

    req(fips_dt_react())
    fips_dt <- fips_dt_react()
    fips_dt <- data.table::as.data.table(fips_dt)
    placetype <- 'FIPS_PLACE'
    ########################################## #
    ## copy of code used in data_up_fips()

    cat("COUNT OF ROWS IN FIPS FILE: ", NROW(fips_dt),"\n"); cat("colnames:", paste0(names(fips_dt), collapse = ","), "\n")
    fips_vec <- fips_from_table(fips_table = fips_dt, addleadzeroes = TRUE, in_shiny = TRUE)
    ftypeUpload <- fipstype_of_valid_fips(fips_vec) # types of the valid codes only, so a code that does not exist cannot make the upload look like a mix of types
    typesUpload <- c('blockgroup', 'tract', 'city', 'county', 'state')

    if (is.null(fips_vec)) {
      # fips_alias <- c('FIPS','fips','fips_code','fipscode','Fips','statefips','countyfips', 'ST_FIPS','st_fips','ST_FIPS','st_fips', 'FIPS.ST', 'FIPS.COUNTY', 'FIPS.TRACT')
      # see fips_from_table(), fixnames_aliases(), and fixcolnames_infer()
      errmsg    = paste0('No FIPS column found. Please use "FIPS" or a synonym.')
      cat(errmsg, "\n")
      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
    } else if (length(intersect(ftypeUpload, typesUpload)) > 1) {
      errmsg    = paste0('This dataset contains more than one type of FIPS code. Analysis can only be ran on datasets with one type of FIPS codes.')
      cat(errmsg, "\n")
      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
    } else {
      disable_buttons[[placetype]] <- FALSE
      # now let ejamit() do the rest for the FIPS case
    }

    fips_vec <- fips_lead_zero(fips_vec)
    fips_is_valid <- fips_valid(fips_vec)

    if (sum(fips_is_valid) > 0) {
      numna <- sum(!fips_is_valid)
      num_notna <- length(fips_vec) - sum(!fips_is_valid)
      invalid_alert[[placetype]] <- numna # this updates the value of the reactive invalid_alert()
      cat("COUNT OF SITES BY FIPS SELECTED (Number of FIPS codes):  "); cat(length(fips_vec), 'total,', num_notna, 'valid,', numna, ' invalid \n')

    } else {
      errmsg    = 'No valid FIPS codes found in this file.'
      cat(errmsg, "\n")
      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)
      fips_vec <- NULL
    }
    ########################################## #

    # fips_vec <- fips_clean_shiny_input(fips_dt = fips_dt, placetype = placetype)
    #
    ## to do this via function would require handling the reactive values correctly and the shiny::validate(errmsg) too
    ## so instead of via function, for now copied same code as used by data_up_fips()
    ## reactiveVal() objects in calling envt whose values may be updated here: invalid_alert, an_map_text_pts, disable_buttons,
    ## and it sometimes does shiny::validate(errmsg)

    ## update the reactive object data_fips_place() with this new vector of fips
    data_fips_place(fips_vec)

  })  %>% shiny::bindEvent(input$fipspicker_done_button)
  # END OF FIPS_PLACE fipspicker
  ################################################################################### #

  ## reactive: places by FIPS (from file upload, or ejamapp() param) ####

  data_up_fips <- reactive({

    xfips <- NULL
    if (is.null(input$ss_upload_fips)) {
      ### nothing uploaded, so check if fips got passed via launch URL or as parameter to ejamapp()
      xfips <- global_or_shinyparam_or_urlparam("fips")
      if (!is.null(xfips)) {
        cat("fips seems to have been passed as parameter to ejamapp() \n")
        ## reflect the fips param (launch-URL or ejamapp) in the radio (layer 2), but don't override
        ## an explicit runtime method choice (layer 3).
        if (!site_method_user_override()) {set_site_method("upload", "FIPS", source = "ejamapp(fips=)/launch-URL")}

        fips_vec <- xfips
        fips_dt <- data.table(fips = fips_vec)
      }
    } else {
      ## fips were uploaded, not passed as parameter to ejamapp()
      req(input$ss_upload_fips) # redundant but ok
      input_file_path <- input$ss_upload_fips$datapath
      ## if acceptable file type, read in; if not, send warning text
      fips_dt <- as.data.table(read_csv_or_xl(fname = input_file_path))
    }
    ########################################## #

    if (!is.null(input$ss_upload_fips) || !is.null(xfips)) {

      placetype <- 'FIPS'
      ########################################## #

      # fips_clean_shiny_input <- function(fips_dt, placetype) {

      cat("COUNT OF ROWS IN FIPS FILE: ", NROW(fips_dt),"\n")
      fips_vec <- fips_from_table(fips_table = fips_dt, addleadzeroes = TRUE, in_shiny = TRUE)
      ftypeUpload <- fipstype_of_valid_fips(fips_vec) # types of the valid codes only, so a code that does not exist cannot make the upload look like a mix of types
      typesUpload <- c('blockgroup', 'tract', 'city', 'county', 'state')

      if (is.null(fips_vec)) {
        # fips_alias <- c('FIPS','fips','fips_code','fipscode','Fips','statefips','countyfips', 'ST_FIPS','st_fips','ST_FIPS','st_fips', 'FIPS.ST', 'FIPS.COUNTY', 'FIPS.TRACT')
        # see fips_from_table(), fixnames_aliases(), and fixcolnames_infer()
        errmsg    = paste0('No FIPS column found. Please use "FIPS" or a synonym.')
        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)
      } else if (length(intersect(ftypeUpload, typesUpload)) > 1) {
        errmsg    = paste0('This dataset contains more than one type of FIPS code. Analysis can only be ran on datasets with one type of FIPS codes.')
        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)
      } else {
        disable_buttons[['FIPS']] <- FALSE
        #cat("COUNT OF FIPS via fips_from_table(): ", length(fips_vec), '\n')
        # now let ejamit() do the rest for the FIPS case
        # fips_vec # ??? this line was here but should have no effect?
      }

      fips_vec <- fips_lead_zero(fips_vec)
      fips_is_valid <- fips_valid(fips_vec)

      if (sum(fips_is_valid) > 0) {
        numna <- sum(!fips_is_valid)
        num_notna <- length(fips_vec) - sum(!fips_is_valid)
        #num_valid_pts_uploaded[['FIPS']] <- num_notna
        invalid_alert[[placetype]] <- numna # this updates the value of the reactive invalid_alert()
        cat("COUNT OF SITES BY FIPS UPLOADED (Number of FIPS codes):  "); cat(length(fips_vec), 'total,', num_notna, 'valid,', numna, ' invalid \n')
        # (fips_vec)
      } else {
        errmsg    = 'No valid FIPS codes found in this file.'
        invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
        an_map_text_pts[[placetype]] <- NULL
        disable_buttons[[placetype]] <- TRUE
        shiny::validate(errmsg)
        fips_vec <- NULL  # ??? ***
      }
      # return(fips)
      # } ## for now, use copy of code, not use it as a function
      ########################################## #

      # fips_vec <- fips_clean_shiny_input(fips_dt = fips_dt, placetype = placetype)
      #
      ## to do this via function would require handling the reactive values correctly and the shiny::validate(errmsg) too
      ## so instead of via function, for now copied same code as used by data_up_fips()
      ## reactiveVal() objects in calling envt whose values may be updated here: invalid_alert, an_map_text_pts, disable_buttons,
      ## and it sometimes does shiny::validate(errmsg)

      fips_vec
      ## update the reactive object data_up_fips() with this new vector of fips
    }
  }) # END OF FIPS UPLOAD
  ################################################################################### #


  ## reactive: latlon by MACT subpart (selected from list) ####

  data_up_mact <- reactive({

    req(isTruthy(input$ss_select_mact))
    placetype = 'MACT'
    if (!exists("frs_by_mact")) dataload_dynamic("frs_by_mact")
    cat("selected MACT:  ")
    cat(paste0(input$ss_select_mact, collapse = ", "), "\n") # but only one MACT is allowed at a time unlike for NAICS
    ## filter frs_by_mact to currently selected subpart
    mact_out <- frs_by_mact[subpart %in% input$ss_select_mact]
    cat("COUNT OF SITES BY MACT: ", NROW(mact_out), "\n")
    ## remove any facilities with invalid latlons before returning?
    #mact_out <- mact_out[!is.na(lat) & !is.na(lon),]
    cat("COUNT OF SITES BY MACT with valid lat lon values: ", NROW(mact_out[!is.na(lat) & !is.na(lon),]), "\n")
    if (is.null(mact_out) || NROW(mact_out) == 0 || all(is.na(mact_out$lat)) || all(is.na(mact_out$lon))) {

      errmsg    = 'No valid locations found under this MACT subpart'

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)

      # invalid_alert[['MACT']] <- nrow(mact_out)

    } else if (NROW(mact_out) > input$max_pts_select) {

      cat("ROW COUNT TOO HIGH from selected MACT subpart(s): ", NROW(mact_out), "\n")

      errmsg    = paste0('Max allowed selection of points is ', as.character(input$max_pts_select))
      placetype = 'latlon'

      invalid_alert[[  placetype]] <- 0    # hide warning of invalid sites
      an_map_text_pts[[placetype]] <- NULL # hide count of uploaded sites
      disable_buttons[[placetype]] <- TRUE
      shiny::validate(errmsg)

    } else {
      disable_buttons[[placetype]] <- FALSE
      # mact_out[, `:=`(ejam_uniq_id = .I,
      #                 valid = !is.na(lon) & !is.na(lat))]
      ## this part could be replaced each time it happens, by the function sitepoints_from_any
      mact_out$ejam_uniq_id <- 1:nrow(mact_out)
      mact_out$valid <- !is.na(mact_out$lon) & !is.na(mact_out$lat)
      data.table::setcolorder(mact_out, 'ejam_uniq_id')
      mact_out$invalid_msg <- NA
      mact_out$invalid_msg[is.na(mact_out$lon) | is.na(mact_out$lat)] <- 'bad lat/lon coordinates'
      invalid_alert[[  placetype]] <- mact_out[valid == F, .N]
      ## return output dataset
      mact_out
    }
  })
  ##################################################### #

  # PLACES ARE READY TO ANALYZE ####

  ## data_uploaded() reactive holds the points or shapefiles or fips ####

  data_uploaded <- reactive({

    ## if >1 upload method used, use the one currently indicated by radio button ss_choose_method

    if        (current_upload_method() == 'latlon'         ) {data_up_latlon()
    } else if (current_upload_method() == 'mapclick'        ) {data_up_mapclick() # lat/lon points the user clicked on the map; handled like uploaded latlon
      #} else if (current_upload_method() == 'latlontypedin'  ) {data_typedin_latlon() # enable if implemented/ready ***
      #} else if (current_upload_method() == 'ECHO'           ) {data_up_echo()        # enable if implemented/ready ***
    } else if (current_upload_method() == 'FRS'            ) {data_up_frs()

    } else if (current_upload_method() == 'EPA_PROGRAM_sel') {data_up_epa_program_sel() # maybe not possible since stored there as 'EPA_PROGRAM'
    } else if (current_upload_method() == 'EPA_PROGRAM_up' ) {data_up_epa_program_up() # maybe not possible since stored there as 'EPA_PROGRAM'
    } else if (current_upload_method() == 'EPA_PROGRAM' ) {data_up_epa_program_up() # probably the only relevant one of these 3

    } else if (current_upload_method() == 'NAICS'          ) {data_up_naics()
    } else if (current_upload_method() == 'SIC'            ) {data_up_sic()
    } else if (current_upload_method() == 'MACT'           ) {data_up_mact()
    } else if (current_upload_method() == 'FIPS'           ) {data_up_fips()    # fips vector to use in ejamit(fips = xyz), not lat/lon values
    } else if (current_upload_method() == 'FIPS_PLACE'     ) {data_fips_place() # fips vector to use in ejamit(fips = xyz), not lat/lon values
    } else if (current_upload_method() == 'SHP'            ) {data_up_shp()     # spatial data.frame to use in ejamit(shapefile = xyz) finding blocks in polygons,     not lat/lon values
    }
  })
  #############################################################################  #

  disable_buttons <- reactiveValues('latlon' = TRUE,
                                    'mapclick' = TRUE,
                                    # 'latlontypedin' = TRUE,
                                    # 'ECHO' = TRUE,
                                    'FRS' = TRUE,

                                    'EPA_PROGRAM_sel' = TRUE,
                                    'EPA_PROGRAM_up' = TRUE,
                                    'NAICS' = TRUE,
                                    'SIC' = TRUE,
                                    'MACT' = TRUE,

                                    'FIPS' = TRUE,
                                    'FIPS_PLACE' = TRUE,
                                    'SHP' = TRUE
  )

  ## disable run, hide preview button, until an upload. input$ss_upload_latlon or whatever and current_upload_method() say there is data uploaded; then enable and show
  observe({

    if (disable_buttons[[current_upload_method()]]) {

      shinyjs::disable(id = 'bt_get_results'); shinyjs::hide(id = 'show_data_preview')
      invalid_alert[[current_upload_method()]] <- 0
      an_map_text_pts[[current_upload_method()]] <- NULL

    } else {
      shinyjs::enable( id = 'bt_get_results'); shinyjs::show(id = 'show_data_preview')
    }

    ## add warning and disable button if radius is set to 0 for points

    if (!(current_upload_method() %in% c('FIPS', 'FIPS_PLACE', 'SHP'))) {

      if (current_slider_val[[current_upload_method()]] == 0) {
        shinyjs::disable(id = 'bt_get_results')
        showNotification(id = 'radius_warning', session = session,
                         duration = NULL, type = 'error', closeButton = F,
                         'Please use a numeric radius greater than 0 for analyzing points.')
      } else if (current_slider_val[[current_upload_method()]] > 0 &&
                 isFALSE(disable_buttons[[current_upload_method()]])) {
        shinyjs::enable(id = 'bt_get_results')
        removeNotification(id = 'radius_warning', session = session)
      } else {
        removeNotification(id = 'radius_warning', session = session)
      }
    } else {
      removeNotification(id = 'radius_warning', session = session)
    }
    if (NROW(data_uploaded()) > input$max_pts_run) {
      shinyjs::disable(id = 'bt_get_results')
      showNotification(id = 'max_pts_warning', session = session,
                       duration = NULL, type = 'error', closeButton = F,
                       paste0('Too many sites provided. This web app currently caps analyses at ', input$max_pts_run,' sites.'))
    } else {
      if (isFALSE(disable_buttons[[current_upload_method()]])) {
        shinyjs::enable(id = 'bt_get_results')
      }
      removeNotification(id = 'max_pts_warning', session = session)
    }
    if (input$testing) {
      cat("Enabled/disabled button to get results, and showed/hid data preview based on current_upload_method() ==  ", current_upload_method(), "\n")
    }
  })
  #############################################################################  #
  #. ####
  # ______ PREVIEW SITES _______ ####
  #. ####

  output$invalid_sites_alert2 <- renderUI({

    req(invalid_alert[[current_upload_method()]])
    build_invalid_alert(
      invalid_count = invalid_alert[[current_upload_method()]],
      method = input$ss_choose_method
    )
  })

  ## initialize reactive for count of uploaded places
  #
  ## ideally recode to be flexible and depend on  default_choices_for_type_of_site_category, default_choices_for_type_of_site_upload
  ## BUT EPA_PROGRAM_up and EPA_PROGRAM_sel were used due to overlap! and note FIPS vs FIPS_PLACE
  # intersect(as.vector(default_choices_for_type_of_site_category), as.vector(default_choices_for_type_of_site_upload))
  ## otherwise this could work:
  # an_map_text_pts <-  reactiveValues()
  # intersect(as.vector(default_choices_for_type_of_site_category), as.vector(default_choices_for_type_of_site_upload))
  # x = union(as.vector(default_choices_for_type_of_site_category), as.vector(default_choices_for_type_of_site_upload))
  # for (i in 1:length(x)) {an_map_text_pts[[x[i]]] <- NULL }

  an_map_text_pts <-  reactiveValues('latlon' = NULL,
                                     'mapclick' = NULL,
                                     # 'latlontypedin' = NULL,
                                     # 'ECHO' = NULL,
                                     'FRS' = NULL,
                                     'EPA_PROGRAM_up' = NULL,
                                     'EPA_PROGRAM_sel' = NULL,
                                     'NAICS' = NULL,
                                     'SIC' = NULL,
                                     'MACT' = NULL,
                                     'FIPS' = NULL,
                                     'FIPS_PLACE' = NULL,
                                     'SHP' = NULL
  )

  observe({
    req(data_uploaded())
    an_map_text_pts[[current_upload_method()]] <- build_sitecount_text(current_upload_method(), data_uploaded())
  })

  ## USAGE ANALYTICS: how the sites were selected ####
  ## Only on a deploy with a PostHog key. Covers every site-selection method that
  ## current_upload_method() can give, and where the sites came from:
  ##   file upload (latlon, SHP, FIPS, FRS, EPA_PROGRAM_up), the launch URL or a ?handoff= token
  ##   (latlon, FIPS, SHP), an ejamapp() parameter (latlon, FIPS, SHP), a menu (NAICS, SIC, MACT,
  ##   EPA_PROGRAM_sel, FIPS_PLACE), the menu's unchanged starting choice, or clicks on the map (mapclick).
  ## usage_selection_source() in utils_usage_analytics.R decides which.

  usage_upload_ids <- c(latlon = "ss_upload_latlon", SHP = "ss_upload_shp", FIPS = "ss_upload_fips",
                        FRS = "ss_upload_frs", EPA_PROGRAM_up = "ss_upload_program")
  usage_last_selection <- NULL # the last selection reported, so each one is reported once
  usage_run_number <- 0L       # analyses started in this session
  usage_run_method <- NULL     # method of the analysis now running
  usage_run_started <- NULL    # when it started; NULL when no analysis is running

  if (usage_on) {
    ## a file arrived (it may still be rejected; see sites_rejected below)
    lapply(names(usage_upload_ids), function(method) {
      observeEvent(input[[usage_upload_ids[[method]]]], {
        f <- input[[usage_upload_ids[[method]]]]
        usage_track("file_uploaded", method = method, file_count = NROW(f),
                    file_bytes = sum(f$size), file_types = usage_codes(f$name, file_types = TRUE))
      })
    })
  }

  ## the current selection: which method, from where, and how many sites (or why it was refused)
  usage_site_selection <- reactive({
    method <- current_upload_method()
    req(length(method) == 1)
    picked <- switch(method,
                     NAICS = input$ss_select_naics, SIC = input$ss_select_sic,
                     MACT = input$ss_select_mact, EPA_PROGRAM_sel = input$ss_select_program, NULL)
    sites <- tryCatch(data_uploaded(), shiny.silent.error = function(e) e)
    rejected <- inherits(sites, "shiny.silent.error")
    if (rejected) {
      req(nzchar(conditionMessage(sites))) # req() with no message means nothing is selected yet
      req(!(method %in% c("NAICS", "SIC", "MACT", "EPA_PROGRAM_sel")) || length(picked) > 0) # an empty menu is not a refusal
    } else {
      req(NROW(sites) > 0)
    }
    upload_id <- usage_upload_ids[method] # NA unless an upload method
    file <- if (is.na(upload_id)) NULL else input[[upload_id]]
    launch <- switch(method, latlon = url_sitepoints(), FIPS = url_fips(), SHP = url_shapefile(), NULL)
    default_pick <- switch(method,
                           NAICS = input$default_naics %||% global_or_param("default_naics"),
                           SIC   = input$default_sic   %||% global_or_param("default_sic"),
                           MACT  = input$default_mact  %||% global_or_param("default_mact"),
                           EPA_PROGRAM_sel = global_or_param("default_epa_program_selected"),
                           NULL)
    via_handoff <- "handoff" %in% names(shiny::parseQueryString(isolate(session$clientData$url_search) %||% ""))
    props <- list(
      method = method,
      method_category = input$ss_choose_method, # upload, dropdown, or mapclick
      source = usage_selection_source(method, file_uploaded = !is.null(file), from_launch_url = !is.null(launch),
                                      via_handoff = via_handoff, picked = picked, default_pick = default_pick)
    )
    if (rejected) {
      props$reason <- substr(conditionMessage(sites), 1, 200) # the message the app showed
      event <- "sites_rejected"
    } else {
      invalid <- invalid_alert[[method]] %||% 0
      props$site_count <- max(NROW(sites) - invalid, 0)
      props$invalid_count <- invalid
      props$codes <- usage_codes(picked) # NAICS, SIC, MACT, or EPA program picked from the menu
      if (method %in% c("FIPS", "FIPS_PLACE")) {
        props$fips_type <- tryCatch(usage_codes(fipstype(as.character(sites), quiet = TRUE)), error = function(e) NULL)
      }
      event <- "sites_selected"
      if (props$site_count == 0) { # such as a file of FRS IDs that are all invalid
        props$reason <- "no valid sites"
        event <- "sites_rejected"
      }
    }
    list(event = event, properties = props,
         key = paste(c(event, unlist(props), file$datapath), collapse = "|")) # datapath differs for each upload
  })
  usage_report_selection <- function(selection) {
    if (is.null(selection) || identical(selection$key, usage_last_selection)) {return(invisible(NULL))}
    usage_last_selection <<- selection$key
    do.call(usage_track, c(list(selection$event), selection$properties))
  }
  if (usage_on) {
    # wait until the selection has stopped changing for 2 seconds, such as during map clicks or typing codes
    usage_site_selection_settled <- debounce(usage_site_selection, 2000)
    observe({
      # analytics must never stop the app, so any error here only skips the report
      selection <- tryCatch(usage_site_selection_settled(), error = function(e) NULL)
      usage_report_selection(selection)
    })
  }

  ## start and end of one analysis (called from the Start Analysis observer)
  usage_run_begin <- function() {
    if (!usage_on) {return(invisible(NULL))}
    selection <- tryCatch(usage_site_selection(), error = function(e) NULL)
    usage_report_selection(selection) # in case Start was clicked before the selection was reported
    usage_run_number <<- usage_run_number + 1L
    usage_run_method <<- submitted_upload_method()
    usage_run_started <<- Sys.time()
    usage_track("analysis_started", run_number = usage_run_number, method = usage_run_method,
                source = selection$properties$source, site_count = selection$properties$site_count,
                radius_miles = submitted_radius_val())
  }
  usage_run_finish <- function(outcome, reason = NULL, step = NULL, site_count = NULL) {
    if (!usage_on || is.null(usage_run_started)) {return(invisible(NULL))} # report each analysis once
    seconds <- round(as.numeric(difftime(Sys.time(), usage_run_started, units = "secs")), 1)
    usage_run_started <<- NULL
    usage_track("analysis_finished", run_number = usage_run_number, method = usage_run_method,
                outcome = outcome, reason = reason, step = step, site_count = site_count, seconds = seconds)
  }

  ## Which points are valid?(and  how many; warn if 0) ####

  output$an_map_text <- renderUI({

    req(data_uploaded())
    HTML(an_map_text_pts[[current_upload_method()]])
  })

  ## Which points are clustered? (may double-count people) ####

  # note this had been done in addlinks_clusters_and_sort_cols()

  # is_clustered <- shiny::reactive({
  #   req(data_uploaded())
  #
  #   # which sites have residents that might also be near others sites?
  #   # circles overlap if 2 facilities are twice the radius apart  # in miles
  #       distance_near_eachother(
  #     lon = data_uploaded()$lon,
  #     lat = data_uploaded()$lat,
  #     distance = 2 * sanitized_radius_now()
  #     ## if switching units between miles and km - not currently used
  #     # distance = ifelse(input$radius_units == 'miles',
  #     #                   2 * sanitized_radius_now(),
  #     #                   2 * sanitized_radius_now() * 0.62137119
  #     #)
  #   )
  # })
  ######################################  #

  # *TABLE of uploaded points ####

  ## reactive for data shown in preview data table
  ## can be adjusted from data_uploaded(), like for FIPS

  data_preview <- reactive({

    req(data_uploaded())
    if (current_upload_method() == "SHP") {
      dt <- data_uploaded() %>%
        sf::st_drop_geometry()
    } else if (current_upload_method() %in% c('FIPS', 'FIPS_PLACE')) {
      dt <- data.frame(FIPS = data_uploaded()) %>%
        dplyr::mutate(type = fipstype(FIPS), name = fips2name(FIPS))
    } else {
      dt <- data_uploaded()
    }
    dt
  })

  output$print_test2_dt <- DT::renderDT(
    ## server = FALSE forces download to include all rows, not just visible ones
    server = TRUE, {

      DT::datatable(data_preview(),

                    ## to add download buttons
                    #extensions = 'Buttons',
                    ##                                   keep rownames in display table
                    rownames = TRUE,                     ### ??? really ?
                    options = list(pageLength = 100,
                                   scrollX = TRUE,
                                   scrollY = '500px',
                                   columnDefs = list(
                                     ##                label rownames to remove from download  ??? really ?
                                     list(
                                       targets = 0, className = "rownames"
                                     )
                                   )
                    ), # end options
                    escape = FALSE) # escape = FALSE may add security issue but makes links clickable in table
    })
  ######################################  #
  ### DOWNLOAD sites - downloadHandler() ####
  ## use external download buttons for preview data
  ## this allows loading the table on the server-side which improves speed and avoids
  ## crashes with larger datasets
  output$download_sites_before_analysis_xl <- downloadHandler(
    filename = 'epa_raw_data_download.xlsx',
    content = function(file) {
      usage_track("download", kind = "site_list", format = "xlsx") # usage analytics, if on
      writexl::write_xlsx(data_preview(), file)
    }
  )
  output$download_sites_before_analysis_csv <- downloadHandler(
    filename = 'epa_raw_data_download.csv',
    content = function(file) {
      usage_track("download", kind = "site_list", format = "csv") # usage analytics, if on
      ## shapefile is not of type data.table
      if (current_upload_method() == 'SHP') {
        readr::write_csv(data_preview(), file, append = F)
      } else {
        data.table::fwrite(data_preview(), file, append = F)
      }
    }
  )
  #############################################################################  #

  # RADIUS SLIDER updates/rules ####

  output$radius_slider_ui <- renderUI({

    valid_radius_default <- is.numeric(input$radius_default) && input$radius_default >= 0.5
    valid_max_miles <- is.numeric(input$max_miles) && input$max_miles > 0

    if (valid_radius_default && valid_max_miles) {
      # Size the slider for the launch-URL method until the app has switched to it. Otherwise
      # the first render uses the default point method, so a launch radius of 0 for a polygon
      # is clamped up to the point minimum (0.5) and that value then sticks (issue 766).
      slider_method <- radius_slider_method()
      slider_min <- current_slider_min[[slider_method]]
      # launch-URL ?radius=/?buffer= wins until the user moves the slider (see the
      # releasing observer below). The URL value is unvalidated, so clamp it to the
      # slider's current [min, max] -- a malformed or stale deep link (e.g.
      # ?radius=999) must not hand sliderInput() an out-of-range value.
      launch_radius <- url_radius()
      if (!is.null(launch_radius)) {
        launch_radius <- min(max(launch_radius, slider_min), input$max_miles)
      }
      shiny::sliderInput(
        inputId = 'radius_now',
        label = "",
        min = slider_min,
        max = input$max_miles,
        # FIPS/polygon methods start at their own remembered value (no buffer by default),
        # not the point-method default radius
        value = launch_radius %||% if (slider_method %in% c("FIPS", "FIPS_PLACE", "SHP")) {
          isolate(current_slider_val[[slider_method]])
        } else {
          input$radius_default
        },
        step = global_or_param("stepradius"),
        post = ' miles'
      )
    } else {
      error_message <- if (!valid_radius_default && !valid_max_miles) {
        "The radius input is disabled because both the default and max miles values are invalid. Please set valid distances in the Advanced Settings tab."
      } else if (!valid_radius_default) {
        "The radius input is disabled because the default miles value is invalid. Please set a valid distance in the Advanced Settings tab."
      } else {
        "The radius input is disabled because the max miles value is invalid. Please set a valid maximum distance in the Advanced Settings tab."
      }
      tags$p(error_message, style = "color: red; font-weight: bold;")
    }
  })

  ## Release the launch-URL radius once the user moves the slider away from it.
  ## Without this, url_radius() would pin every later re-render of the slider
  ## (e.g. after an upload-method change) back to the launch value, overriding
  ## the user's current selection. While the slider is untouched, the launch
  ## value deliberately persists across re-renders (the user asked for that
  ## radius in the URL); after the user moves it, re-renders revert to the
  ## pre-existing behavior (input$radius_default).
  observeEvent(input$radius_now, {
    launch_val <- url_radius()
    if (!is.null(launch_val) && is.numeric(input$radius_now)) {
      # Compare against the launch value AS CLAMPED into the slider's current
      # [min, max] (the renderUI clamps it the same way): for an out-of-range
      # deep link like ?radius=999 the slider legitimately shows max_miles, and
      # that programmatic clamp must not be mistaken for a user change (which
      # would unpin the launch radius on the very first render).
      slider_min <- current_slider_min[[radius_slider_method()]]
      launch_clamped <- if (is.numeric(input$max_miles) && is.numeric(slider_min)) {
        min(max(launch_val, slider_min), input$max_miles)
      } else {
        launch_val
      }
      if (!isTRUE(all.equal(input$radius_now, launch_clamped))) {
        url_radius(NULL)
      }
    }
  }, ignoreInit = TRUE)

  ## The launch-URL method is in effect now, so size the slider by the current method again.
  ## Runs before the slider re-renders (priority), so the slider renders once for that method.
  observe({
    if (identical(current_upload_method(), url_upload_method())) {url_upload_method(NULL)}
  }, priority = 10)

  ## disable radius slider when FIPS is selected
  observe({
    if (current_upload_method() %in% c('FIPS', 'FIPS_PLACE')) {
      shinyjs::disable(id = 'radius_now')
    } else {
      shinyjs::enable(id = 'radius_now')
    }
  })

  ## create different initial (and minimum?) radius values for each site selection type
  ### input$radius_default is set in advanced tab by global_defaults_*.R and then based on user input if any
  ### or via e.g., radius=3.1 or radius_shapefile=1 param that can be provided to ejamapp()
  #minr = global_or_param("minradius")
  current_slider_min <- list(
    # constants defined in global_defaults_*.R
    'latlon' =  global_or_param("minradius"),
    'mapclick' =  global_or_param("minradius"),
    'NAICS' =  global_or_param("minradius"),
    'SIC' =  global_or_param("minradius"),
    'FRS' =  global_or_param("minradius"),
    'MACT' =  global_or_param("minradius"),
    'EPA_PROGRAM_up' =  global_or_param("minradius"),
    'EPA_PROGRAM_sel' =  global_or_param("minradius"),
    'FIPS' = global_or_param("minradius_shapefile"),
    'FIPS_PLACE' = global_or_param("minradius_shapefile"),
    'SHP' = global_or_param("minradius_shapefile") # but disabled for FIPS
  )
  current_slider_val <- reactiveValues(
    # these are just placeholders that should get updated at startup, though.
    'latlon' = 1,
    'mapclick' = 1,
    'NAICS' = 1,
    'SIC' = 1,
    'FRS' = 1,
    'MACT' = 1,
    'EPA_PROGRAM_up' = 1,
    'EPA_PROGRAM_sel' = 1,
    'FIPS' = global_or_param("minradius_shapefile"),
    'FIPS_PLACE' = global_or_param("minradius_shapefile"),
    'SHP' = global_or_param("minradius_shapefile")  # but disabled for FIPS
  )

  ## record radius at time of analysis
  submitted_radius_val <- reactiveVal(NULL)

  # set/update based on advanced tab set by global_defaults_*.R and then might be changed by a user

  observe({
    # Sanitize the input: Convert to numeric or set a default value
    sanitized_miles <- as.numeric(input$radius_default)
    # Handle cases where the input cannot be converted to a numeric value
    if (is.na(sanitized_miles)) {
      sanitized_miles <- 0
    }
    these <- c(
      'latlon',
      'mapclick',
      'FRS',
      'EPA_PROGRAM_up',
      'EPA_PROGRAM_sel',
      'NAICS',
      'SIC',
      'MACT'
      # note   FIPS, FIPS_PLACE, and SHP types handled separately
    )
    for (this in these) {
      current_slider_val[[this]] <- sanitized_miles
    }
  }) %>% bindEvent(input$radius_default)

  # set/update based on advanced tab set by global_defaults_*.R and then might be changed by a user

  observe({
    these <- c("FIPS", "FIPS_PLACE", "SHP") # but disabled for FIPS etc
    for (this in these) {current_slider_val[[this]] <- input$radius_default_shapefile}
  }) %>% bindEvent(input$radius_default_shapefile)

  ## update/restore previous radius (and reset the min value) when site selection type changes/changes back
  ## A launch-URL ?radius=/?buffer= (url_radius) wins over the per-method remembered
  ## value until the user moves the slider: the launch handler itself switches the
  ## site method, which fires this observer -- without the url_radius() override it
  ## would immediately overwrite the launch radius with the per-method placeholder,
  ## and the releasing observer would then mistake that programmatic write for a
  ## user action and unpin the launch value. (bindEvent limits the trigger to
  ## current_upload_method(), so reading url_radius() here adds no reactive edge.)
  observe({
    updateSliderInput(session = session, inputId = 'radius_now',
                      value = url_radius() %||% current_slider_val[[radius_slider_method()]])
  }) %>% bindEvent(current_upload_method())

  ## update stored radius when slider changes
  # except this would initially save the one current radius (default) as the current value for all methods including shapefiles which we dont want to do
  observe({
    # until the app has switched to the launch-URL method, the slider is sized for that method,
    # so its value belongs to that method, not the one still current
    current_slider_val[[radius_slider_method()]] <- sanitized_radius_now()
  }) %>% bindEvent(sanitized_radius_now())

  ## Create separate radius label to allow line break
  output$radius_label <- renderUI({
    val <- sanitized_radius_now()
    lab <- paste0('<b>Distance from Site: <br/>', val, ' miles ','(',round(val / 0.62137119, 2), ' km)</b>')
    HTML(lab)
  })
  ###################################################################################### #

  # *MAP of uploaded/selected places ####

  orig_leaf_map <- reactive({

    req(current_upload_method())

    if (current_upload_method() == 'mapclick') {
      ## stable base map for click-to-add. Deliberately does NOT depend on the clicked points,
      ## so adding/removing a point does not tear down and re-zoom the map; the leafletProxy()
      ## observer below draws/updates the point circles + markers incrementally.
      ## onRender adds a small tooltip that follows the cursor showing the lat,lon under the
      ## pointer, so the user can aim a click. (pointer-events:none on leaflet tooltips means it
      ## never blocks the click.)
      return(
        leaflet::leaflet() %>%
          leaflet::addTiles() %>%
          leaflet::setView(lng = -98.5795, lat = 39.8283, zoom = 4) %>%
          htmlwidgets::onRender(
            "function(el, x) {
               var map = this;
               var tip = L.tooltip({permanent: true, direction: 'right', offset: [12, 0],
                                    opacity: 0.9, className: 'mapclick-latlon-tip'});
               var shown = false;
               map.on('mousemove', function(e) {
                 tip.setLatLng(e.latlng)
                    .setContent('lat,lon: ' + e.latlng.lat.toFixed(5) + ', ' + e.latlng.lng.toFixed(5));
                 if (!shown) { tip.addTo(map); shown = true; }
               });
               map.on('mouseout', function() { if (shown) { map.removeLayer(tip); shown = false; } });
             }"
          )
      )
    }

    # ***
    ## or...
    # mapfast(data_uploaded(), radius = sanitized_radius_now(), column_names = "ej")
    req(data_uploaded())
    req(current_upload_method())

    if ("SHP" %in% current_upload_method()) {
      ## ---------------------------------------------- __MAP SHAPES uploaded ####

      canmap <- TRUE
      max_pts <- input$max_shapes_map
      if (num_valid_pts_uploaded[['SHP']] > max_pts) {
        # add code here to show just a sample, subset up to max allowed as done for points? maybe doesnt make as much sense for polygons or FIPS ***
        warning(paste0('Too many uploaded polygons (> ', prettyNum(max_pts, big.mark = ','),') for map to show'))
        validate(paste0('Too many uploaded polygons (> ', prettyNum(max_pts, big.mark = ','),') for map to show'))
        canmap <- FALSE
      } else {
        req(data_uploaded())
        bbox <- sf::st_bbox(data_uploaded())
        leaflet::leaflet() %>%
          leaflet::addTiles() %>%
          leaflet::fitBounds(
            lng1 = as.numeric(bbox[1]), lng2 = as.numeric(bbox[3]),
            lat1 = as.numeric(bbox[2]), lat2 = as.numeric(bbox[4])
          )
        #try(map_shapes_leaflet(shapes = data_uploaded() %>% st_zm())) # popups?
      }

    } else if (current_upload_method() %in% c('FIPS', 'FIPS_PLACE')) {

      ## ---------------------------------------------- __MAP FIPS CENSUS UNITS uploaded ####

      canmap <- TRUE
      max_pts <- input$max_shapes_map
      if (NROW(data_uploaded()) > max_pts) {
        # add code here to show just a sample, subset up to max allowed as done for points? maybe doesnt make as much sense for polygons or FIPS ***
        canmap <- FALSE
        warning(paste0('Too many FIPS polygons (> ', prettyNum(max_pts, big.mark = ','),') for map to show'))
        validate(paste0('Too many FIPS polygons (> ', prettyNum(max_pts, big.mark = ','),') for map to show'))
      } else {

        ### **Download FIPS Boundaries via API ---------------------------- ####

        ## map only the valid FIPS, so one invalid code does not stop the map of the others
        fips_to_map <- data_uploaded()
        fips_to_map <- fips_to_map[fips_valid(fips_to_map)]
        FTYPES <- fipstype(fips_to_map)
        # make sure all FTYPES are in one of the 5 categories
        if (length(fips_to_map) > 0 && all(FTYPES %in% c("state", "county", "city", "tract", "blockgroup"))) {
          shps <- tryCatch({
            shapes_from_fips(fips_to_map) # download boundaries
          }, error = function(e) {
            canmap <- FALSE
            warning(e$message)
            validate(need(FALSE, e$message))
          })
        } else {
          canmap <- FALSE
          msg <- "cannot map FIPS types other than states, counties, cities/CDPs, tracts, or blockgroups"
          warning(msg, "\n")
          validate(msg)
        }
        if (canmap) {
          # Check for and fix topologically invalid geometries
          if (!is.null(shps) && any(!sf::st_is_valid(shps))) {
            warning("Fixing topologically invalid geometries")
            shps <- sf::st_make_valid(shps)
          }
          xyz <- try(map_shapes_leaflet(shps), silent = TRUE)  # , popup = popup_from_any(shps) # a slightly better popup than default
          if (inherits(xyz, "try-error")) {
            canmap <- FALSE
            msg <- "Problem with map_shapes_leaflet() function"
            warning(msg, "\n")
            validate(msg)
          } else {xyz}
        }
      }

    } else {
      ## ---------------------------------------------- __MAP LAT LON points uploaded ####

      max_pts <- input$max_pts_map # was the fixed max_pts_map
      valid = !is.na(data_uploaded()$lon) & !is.na(data_uploaded()$lat)
      if (NROW(data_uploaded()[valid, ]) > max_pts) { # would have already been stopped probably
        ## Max allowed points was exceeded!
        if (NROW(data_uploaded()[valid, ]) > input$max_pts_run) {
          cat("Too many valid points to analyze?\n")
          validate(paste0('Too many valid points (> ', prettyNum(input$max_pts_run, big.mark = ','),
                          ') uploaded for analysis'))
        } else {
          # showNotification(paste0('Too many valid points (> ', prettyNum(max_pts, big.mark = ','),
          #                 ') uploaded to map all quickly, but you can still run the analysis on all.'))
          cat("Too many valid points to map all quickly? input$max_pts_map was exceeded\n")
          ## if >1,000 points, leaflet groups them into clusters, so no need here to map only a sample except maybe in extreme cases?
          # sampling_of_rows <- sample(1:nrow(data_uploaded()[!is.na(data_uploaded()$lat) &
          #                                                     !is.na(data_uploaded()$lon),]), max_pts)
          # data_tomap <- data_uploaded()[!is.na(data_uploaded()$lat) &
          #                                 !is.na(data_uploaded()$lon),][sampling_of_rows, ]
          data_tomap <- data_uploaded()[!is.na(data_uploaded()$lat) &
                                          !is.na(data_uploaded()$lon),]
          ## If more than one valid point...
          if (NROW(data_tomap) > 1) {
            leaflet::leaflet() %>%
              leaflet::addTiles() %>%
              leaflet::fitBounds(lng1 = min(data_tomap$lon, na.rm = T),
                                 lng2 = max(data_tomap$lon, na.rm = T),
                                 lat1 = min(data_tomap$lat, na.rm = T),
                                 lat2 = max(data_tomap$lat, na.rm = T))
            ## if only one valid point
          } else {
            leaflet::leaflet() %>%
              leaflet::addTiles() %>%
              leaflet::setView(lat = data_tomap$lat, lng = data_tomap$lon, zoom = 10)
          }
        }
      } else {
        data_tomap <- data_uploaded()[valid, ]
      }

      ## guard: no valid lat/lon rows at all
      if (NROW(data_tomap) == 0) {
        shiny::validate("No valid lat/lon coordinates found in uploaded data.")
      }

      ## ready to create map
      ## If more than one valid point...
      if (NROW(data_tomap) > 1) {
        leaflet::leaflet() %>%
          leaflet::addTiles() %>%
          leaflet::fitBounds(lng1 = min(data_tomap$lon, na.rm = T),
                             lng2 = max(data_tomap$lon, na.rm = T),
                             lat1 = min(data_tomap$lat, na.rm = T),
                             lat2 = max(data_tomap$lat, na.rm = T))
        ## if only one valid point
      } else {
        leaflet::leaflet() %>%
          leaflet::addTiles() %>%
          leaflet::setView(lat = data_tomap$lat, lng = data_tomap$lon, zoom = 10)
      }

    } # end of mapping points
  }) # end of orig_leaf_map to show selected places
  ####################################################  #

  ## __ render map of uploaded  ####

  output$an_leaf_map <- leaflet::renderLeaflet({

    ## For the click-to-add method, render a stable base map that does NOT depend on the clicked
    ## points (otherwise the whole map would be rebuilt and re-zoomed on every click). The points
    ## are drawn/updated incrementally by the leafletProxy() observer below.
    method <- tryCatch(current_upload_method(), error = function(e) NULL)
    if (isTRUE(method == 'mapclick')) {
      return(orig_leaf_map())
    }

    ## check if data has been uploaded yet
    ## make errors silent by default; print below
    m <- try(data_uploaded(), silent = TRUE)
    ## if no data, show empty map
    if (inherits(m, 'try-error')) {
      ## only print non-empty error messages
      error_msg <- attr(m,'condition')$message
      if (error_msg != "") {print(paste0("Error: ", error_msg))}
      # blank US map
      leaflet::leaflet() %>% leaflet::addTiles() %>%
        leaflet::setView(lat = 39.8283, lng = -98.5795, zoom = 4)
    } else {
      ## try to load the reactive map
      tryCatch({orig_leaf_map()},
               error = function(e) {validate(conditionMessage(e))}
      )
    }
  })
  ###################################################################################### #
  # . --------------------------------------------------------------- # ###

  #. ####
  # ______ RUN ANALYSIS ________####
  #. ####

  download_ready_for_report_header_and_tables <- reactiveVal(FALSE)
  download_ready_for_report_map <- reactiveVal(FALSE)
  download_ready_for_report_plot <- reactiveVal(FALSE)
  # download_ready_for_report_footer_version_date <- reactiveVal(FALSE) # quick, assume ready

  ## data_processed()  reactive holds results of ejamit()
  if (isTRUE(getOption("shiny.testmode"))) {
    observe({
      shiny::exportTestValues(
        analysis_complete = analysis_complete(),
        multisite_report_download_ready =
          download_ready_for_report_header_and_tables() &&
          download_ready_for_report_map() &&
          download_ready_for_report_plot()
      )
    })
  }

  # Wake the EJAM API on this session's first Start click (EJAM#772), so that a
  # one-site report link clicked after the analysis does not wait for the API to
  # start. The browser sends the request; R does not wait for it. Not on app
  # launch: someone only browsing should not start an API container.
  ejamapi_wake_sent <- FALSE

  observeEvent(input$bt_get_results, withCallingHandlers({  # (button is pressed)

    if (!ejamapi_wake_sent) {
      ejamapi_wake_sent <<- TRUE
      wake_js <- tryCatch(ejamapi_wake_js(), error = function(e) NULL)
      if (!is.null(wake_js)) {try(shinyjs::runjs(wake_js), silent = TRUE)}
    }

    analysis_complete(FALSE)
    # Release the previous analysis's results now, so this analysis can reuse that memory.
    # Outputs that use data_processed() update only after this observer finishes, so they
    # show the new results, or none if this analysis stops with an error.
    data_processed(NULL)
    # disable download buttons until finished analysis
    download_button_disable_js(id = 'download_report_multisite')
    download_button_disable_js(id = 'download_results_spreadsheet')
    download_ready_for_report_header_and_tables(FALSE)
    download_ready_for_report_map(FALSE)
    download_ready_for_report_plot(FALSE)
    # download_ready_for_report_footer_version_date(FALSE) # quick, assume ready

    submitted_upload_method(current_upload_method())
    submitted_radius_val(current_slider_val[[submitted_upload_method()]])
    usage_run_begin() # usage analytics, if on

    showNotification('Processing sites now!', type = 'message', duration = 1)

    ## progress bar setup overall for getting blocks at/near sites and then doaggregate()
    ## and done here once for all cases: fips, shp, and latlon sitetype
    progress_all <- shiny::Progress$new(min = 0, max = 1)
    progress_all$set(value = 0, message = 'Step 1 of 3', detail = 'Getting census blocks at/near each site')
    ejamitRunTimeNotification <- NULL
    show_ejamit_runtime_estimate <- function(rows, radius = 0, analysis_type, analysis_subtype = NULL) {
      if (length(rows) == 0 || is.na(rows) || rows < 1) {
        return(invisible(NULL))
      }
      runtime_estimate <- try(
        speed_ejamit_runtime_estimate(
          rows = rows,
          radius = radius,
          analysis_type = analysis_type,
          analysis_subtype = analysis_subtype,
          target = "webapp_report",
          profile = "live_v3.2022.2"
        ),
        silent = TRUE
      )
      if (inherits(runtime_estimate, "try-error")) {
        return(invisible(NULL))
      }
      progress_all$set(value = 0, message = 'Step 1 of 3', detail = runtime_estimate$message)
      if (runtime_estimate$seconds_fit > 30) {
        ejamitRunTimeNotification <<- showNotification(
          runtime_estimate$message,
          type = 'message',
          duration = NULL
        )
      }
      invisible(runtime_estimate)
    }
    ## if a step of the analysis stopped with an error (see analysis_step_in_app()):
    ## close progress bars, tell the user why, and end this analysis quietly
    stop_failed_analysis <- function(failed, ...) {
      usage_run_finish("failed", reason = failed$reason, step = failed$step)
      for (p in list(progress_all, ...)) {try(p$close(), silent = TRUE)}
      if (!is.null(ejamitRunTimeNotification)) {removeNotification(ejamitRunTimeNotification)}
      invisible(gc()) # free what the stopped analysis had allocated
      showNotification(failed$message, type = 'error', duration = NULL)
      req(FALSE) # stops this observer without ending the session
    }

    ################################################# #
    # > ejamit() for FIPS  ####
    if (submitted_upload_method() %in% c('FIPS', 'FIPS_PLACE')) {  # if FIPS, do everything in 1 step right here.
      fips_for_prediction <- analysis_step_in_app({
        fips_uploaded_for_prediction <- data_uploaded()
        fips_for_prediction <- if (is.data.frame(fips_uploaded_for_prediction)) {
          fips_from_table(fips_uploaded_for_prediction, addleadzeroes = TRUE, in_shiny = TRUE)
        } else {
          fips_lead_zero(fips_uploaded_for_prediction)
        }
        fips_for_prediction[fips_valid(fips_for_prediction)]
      }, step = "checking FIPS codes")
      if (inherits(fips_for_prediction, "analysis_failed")) {stop_failed_analysis(fips_for_prediction)}
      show_ejamit_runtime_estimate(
        rows = length(fips_for_prediction),
        radius = submitted_radius_val(),
        analysis_type = "fips",
        analysis_subtype = speed_fips_analysis_subtype(fips_for_prediction)
      )

      out <- analysis_step_in_app(ejamit(fips = data_uploaded(),              # unlike for SHP or latlon cases, this could include invalid FIPS!
                    updateProgress_getblocks = NULL, # differs in shp vs latlon cases, unused in fips case.
                    in_shiny = TRUE, # used only in fips case, passed to getblocksnearby_from_fips()

                    download_city_fips_bounds = global_or_param("default_download_city_fips_bounds"),
                    download_noncity_fips_bounds = global_or_param("default_download_noncity_fips_bounds"),

                    # Allow user-selected buffer radius for FIPS/FIPS_PLACE.
                    # (Previously hard-coded to 999, which prevented the new buffering support from being reachable via the web app.)
                    radius = submitted_radius_val(),

                    maxradius = input$maxradius,
                    avoidorphans = isTRUE(as.logical(input$avoidorphans)),
                    # quadtree = localtree,

                    # countcols      = NULL,
                    # wtdmeancols    = NULL,
                    # calculatedcols = NULL,
                    # calctype_maxbg = NULL,
                    # calctype_minbg = NULL,

                    subgroups_type      = input$subgroups_type,
                    extra_demog         = isTRUE(as.logical(input$extra_demog)),
                    include_ejindexes   = isTRUE(as.logical(input$include_ejindexes)),
                    calculate_ratios    = isTRUE(as.logical(input$calculate_ratios)),
                    need_proximityscore = isTRUE(as.logical(input$need_proximityscore)), # not relevant for FIPS
                    # infer_sitepoints = FALSE,
                    # need_blockwt = TRUE,

                    thresholds   = list(input$an_thresh_comp1, input$an_thresh_comp2), # thresholds = list(90, 90), # or 80,80
                    threshnames  = list(input$an_threshnames1, input$an_threshnames2), # list(c(names_ej_pctile, names_ej_state_pctile), c(names_ej_supp_pctile, names_ej_supp_state_pctile)),
                    threshgroups = list(sanitized_an_threshgroup1(), sanitized_an_threshgroup2()), # list("EJ-US-or-ST", "Supp-US-or-ST")

                    # "reports" param here controls which URL/report columns to create.
                    # and could change to be an input$ in advanced tab possibly
                    reports = global_or_param("default_reports"),

                    progress_all = progress_all,
                    silentinteractive = TRUE,
                    quiet = TRUE,
                    testing = input$testing
      ))
      if (inherits(out, "analysis_failed")) {stop_failed_analysis(out)}
      # sitetype is "fips" and
      # now includes area_sqmi columns as output of ejamit(), for fips case, but if download_fips_bounds_to_calc_areas=F, it is NA values

      ## note which FIPS dropped by ejamit() (i.e., in getting step or doagg step) as invalid,
      ## and add those back into results as mostly empty rows (which non-FIPS cases do later)
      if (is.null(out)) {
        usage_run_finish("failed", reason = "no_valid_blockgroups")
        validate('No valid blockgroups found matching these FIPS codes.')
      }
      # end of ejamit() for FIPS

      ################################################# #
    } else { # everything other than FIPS code analysis:
      #############################################################################  #

      # > ejamit() for POLYGONS / SHAPEFILES ####

      if (submitted_upload_method() == "SHP") {

        rad_buff <- sanitized_radius_now()
        if (!is.na(rad_buff) && rad_buff > 0) {
          # if (!silentinteractive) {
          cat('Adding buffer around each polygon.\n')
          # }
          shp <- analysis_step_in_app(shape_buffered_from_shapefile(
            shapefile = data_uploaded(),
            radius.miles =  rad_buff
          ), step = "shape_buffered_from_shapefile()") # default crs
          if (inherits(shp, "analysis_failed")) {stop_failed_analysis(shp)}
        } else {
          shp <- data_uploaded()
        }
        show_ejamit_runtime_estimate(
          rows = NROW(shp),
          radius = sanitized_radius_now(),
          analysis_type = "shapefile",
          analysis_subtype = "polygon"
        )

        ## progress bar to show getblocksnearby status
        progress_getblocks_shp <- shiny::Progress$new(min = 0, max = 1)
        progress_getblocks_shp$set(value = 0, message = '0% done')
        updateProgress_getblocks_shp <- function(value = NULL, message_detail=NULL, message_main = '0% done') {
          if (is.null(value)) { # - If value is NULL, it will move the progress bar 1/20 of the remaining distance.
            value <- progress_getblocks_shp$getValue()
            value <- value + (progress_getblocks_shp$getMax() - value) / 10
            message_main = paste0(value*100, '% done')
          }
          progress_getblocks_shp$set(value = value, message = message_main, detail = message_detail)
        }

        out <- analysis_step_in_app(ejamit(shapefile = shp,
                      updateProgress_getblocks = updateProgress_getblocks_shp, # differs in shp vs latlon cases, unused in fips case.
                      in_shiny = TRUE, # used only in fips case, passed to getblocksnearby_from_fips()

                      radius = sanitized_radius_now(),

                      maxradius = input$maxradius,
                      avoidorphans = input$avoidorphans,
                      # quadtree = localtree,

                      # countcols      = NULL,
                      # wtdmeancols    = NULL,
                      # calculatedcols = NULL,
                      # calctype_maxbg = NULL,
                      # calctype_minbg = NULL,

                      subgroups_type      = input$subgroups_type,
                      extra_demog         = isTRUE(as.logical(input$extra_demog)),
                      include_ejindexes   = isTRUE(as.logical(input$include_ejindexes)),
                      calculate_ratios    = isTRUE(as.logical(input$calculate_ratios)),
                      need_proximityscore = isTRUE(as.logical(input$need_proximityscore)),
                      # infer_sitepoints = FALSE,
                      # need_blockwt = TRUE,

                      thresholds   = list(input$an_thresh_comp1, input$an_thresh_comp2), # thresholds = list(90, 90), # or 80,80
                      threshnames  = list(input$an_threshnames1, input$an_threshnames2), # list(c(names_ej_pctile, names_ej_state_pctile), c(names_ej_supp_pctile, names_ej_supp_state_pctile)),
                      threshgroups = list(sanitized_an_threshgroup1(), sanitized_an_threshgroup2()), # list("EJ-US-or-ST", "Supp-US-or-ST")

                      # "reports" param here controls which URL/report columns to create.
                      # and could change to be an input$ in advanced tab possibly
                      reports = global_or_param("default_reports"),

                      progress_all = progress_all,
                      silentinteractive = TRUE,
                      quiet = TRUE,
                      testing = input$testing
        ))
        if (inherits(out, "analysis_failed")) {stop_failed_analysis(out, progress_getblocks_shp)}

        ## close getblocks progress bar
        progress_getblocks_shp$close()
      } # end of ejamit() for SHP type
      ################################################# #

      # > ejamit() for LAT/LON  POINTS  ####

      if (!(submitted_upload_method() %in% c('SHP', 'FIPS', 'FIPS_PLACE'))) {  # if LATITUDE AND LONGITUDE (POINTS), find blocks nearby
        sitepoints_for_prediction <- data_uploaded()
        n_points_for_prediction <- if (is.data.frame(sitepoints_for_prediction) && "valid" %in% names(sitepoints_for_prediction)) {
          sum(sitepoints_for_prediction$valid, na.rm = TRUE)
        } else {
          NROW(sitepoints_for_prediction)
        }
        show_ejamit_runtime_estimate(
          rows = n_points_for_prediction,
          radius = sanitized_radius_now(),
          analysis_type = "points",
          analysis_subtype = "point_buffer"
        )

        ## progress bar to show getblocksnearby (now all of ejamit actually) status
        progress_getblocks <- shiny::Progress$new(min = 0, max = 1)
        progress_getblocks$set(value = 0, message = '0% done')
        updateProgress_getblocks <- function(value = NULL, message_detail = NULL, message_main = '0% done') {
          if (is.null(value)) { # - If value is NULL, it will move the progress bar 1/20 of the remaining distance.
            value <- progress_getblocks$getValue()
            value <- value + (progress_getblocks$getMax() - value) / 20
            message_main = paste0(value*100, '% done')
          }
          progress_getblocks$set(value = value, message = message_main, detail = message_detail)
        }

        out <-  analysis_step_in_app(ejamit(sitepoints = data_uploaded(),
                       updateProgress_getblocks = updateProgress_getblocks, # differs in shp vs latlon cases, unused in fips case.
                       in_shiny = TRUE, # used only in fips case, passed to getblocksnearby_from_fips()

                       radius = sanitized_radius_now(),

                       maxradius = input$maxradius,
                       avoidorphans = input$avoidorphans,
                       # quadtree = localtree,

                       # countcols      = NULL,
                       # wtdmeancols    = NULL,
                       # calculatedcols = NULL,
                       # calctype_maxbg = NULL,
                       # calctype_minbg = NULL,

                       subgroups_type      = input$subgroups_type,
                       extra_demog         = isTRUE(as.logical(input$extra_demog)),
                       include_ejindexes   = isTRUE(as.logical(input$include_ejindexes)),
                       calculate_ratios    = isTRUE(as.logical(input$calculate_ratios)),
                       need_proximityscore = isTRUE(as.logical(input$need_proximityscore)), # not relevant for FIPS
                       # infer_sitepoints = FALSE,
                       # need_blockwt = TRUE,

                       thresholds   = list(input$an_thresh_comp1, input$an_thresh_comp2), # thresholds = list(90, 90), # or 80,80
                       threshnames  = list(input$an_threshnames1, input$an_threshnames2), # list(c(names_ej_pctile, names_ej_state_pctile), c(names_ej_supp_pctile, names_ej_supp_state_pctile)),
                       threshgroups = list(sanitized_an_threshgroup1(), sanitized_an_threshgroup2()), # list("EJ-US-or-ST", "Supp-US-or-ST")

                       # "reports" param here controls which URL/report columns to create.
                       # and could change to be an input$ in advanced tab possibly
                       reports = global_or_param("default_reports"),

                       progress_all = progress_all,
                       silentinteractive = TRUE,
                       quiet = TRUE,
                       testing = input$testing
        ))
        if (inherits(out, "analysis_failed")) {stop_failed_analysis(out, progress_getblocks)}

        ## close getblocks progress bar
        progress_getblocks$close()
        sitetype <- ejamit_sitetype_from_output(out)

        ## stop and return NULL if no valid sites left after doaggregate
        if (all(!out$results_bysite$valid)) {
          message('No valid sites remaining. Quitting analysis')
          usage_run_finish("failed", reason = "no_valid_sites")
          data_processed(NULL)

          #progress_doagg$close()
          progress_all$close()
          shiny::showNotification('No valid site remaining, so the analysis was stopped. Please try a larger buffer radius or different dataset.', type = 'error', duration = 5)
          validate('No valid sites remaining - analysis stopped')
        }

        ## close doaggregate progress bar
        # progress_doagg$close()
      } # end of ejamit() for latlon
    } # end of ejamit() for non-fips, ie all latlon or shapefile aggregation
    # done with all ways of analyzing ...  latlon, Shapefiles, and FIPS codes

    ## assign doaggregate output to data_processed reactive
    data_processed(out)

    ## update overall progress bar
    progress_all$inc(1/3, message = 'Step 3 of 3', detail = 'Summarizing')

    #############################################################################  #

    ## update overall progress bar
    progress_all$inc(1/3, message = 'Done processing! Loading results now', detail = NULL)
    num_invalid_sites <- NROW(data_processed()$results_bysite[data_processed()$results_bysite$valid == F,])

    if (num_invalid_sites > 0) {
      showNotification(paste(num_invalid_sites, " sites were excluded from the Community Report results. Refer to the 'Invalid Reason' column in the details panel for more information."),
                       type = "warning", duration = 7)
    }

    ## close overall progress bar
    progress_all$close()

    if (exists("ejamitRunTimeNotification") && !is.null(ejamitRunTimeNotification)) {
      removeNotification(ejamitRunTimeNotification)
    }
    ## switch tabs and jump to top of screen
    shinyjs::js$toTop();
    showTab(session = session, inputId = 'all_tabs', target = 'See Results') # in case was hidden because app had just launched
    updateTabsetPanel(session = session, inputId = "all_tabs",     selected = "See Results")
    updateTabsetPanel(session = session, inputId = 'results_tabs', selected = 'Community Report')
    analysis_complete(TRUE)
    usage_run_finish("success", site_count = NROW(data_processed()$results_bysite) - num_invalid_sites)
  }, error = function(e) {
    # usage analytics: an analysis stopped some other way (the error itself still stops it as before)
    usage_run_finish("failed", reason = if (inherits(e, "shiny.silent.error")) "stopped" else analysis_error_reason(e))
  }))  # end of observeEvent based on Start analysis button called input$bt_get_results

  #############################################################################  #
  # if (input$calculate_ratios) {  ## ratios can be dropped from output table of results but are used by summary report, plots, etc. so simplest is to still calculate them
  #############################################################################  #
  # . 4) ratios ####
  # ______ AVERAGES and RATIOS TO AVG
  #
  # # *** Ratios were already calculated by doaggregate()
  # # *** UNLESS somehow the user has changed the defaults to doaggregate(  calculate_ratios = FALSE  )
  #
  # ############################# #
  # ##   demog RATIOS of overall scores to US or state D AVG ####
  #
  ratio.to.us.d <- reactive({unlist(
    data_processed()$results_overall[ , c(..names_d_ratio_to_avg, ..names_d_subgroups_ratio_to_avg)]
  ) })
  #############################################################################  #
  # }
  #############################################################################  #
  # . --------------------------------------------------------------- ####
  #. ## ##
  # ______ SEE RESULTS _________ ####
  #. ####

  date_in_user_timezone <- reactive({
    # default to LA timezone if client timezone  missing/bad
    default_tz = "America/Los_Angeles"
    client_tz <- input$client_tz
    if (!is.null(client_tz) && nzchar(client_tz) && client_tz %in% OlsonNames()) {
      tz <- client_tz
    } else {
      tz <- default_tz
    }
    format(
      lubridate::with_tz(Sys.time(), tzone = tz),
      "%B %d, %Y")
  })
  # #############################################################################  #

  # ______ SUMMARY RESULTS, results_overall _________ ####
  #. ####
  # REPORT Multisite - VIEW in UI ####

  # *** The code here builds the html report shown in the shiny app but also see separate code used to download it.

  ## * HEADER + TABLES ####

  ### . pop count rounded ####
  total_pop <- reactive({
    req(data_processed())
    round(data_processed()$results_overall$pop, table_rounding_info("pop") )
  })

  ### . title of analysis  (from UI textbox)  ####
  # Unless user changes it here, use a standard title that has been determined by global_defaults_*.R but then optionally modified by advanced settings tab
  output$analysis_title_ui <- renderUI({
    shiny::textInput(inputId = 'analysis_title',
                     label = 'Name of Your Analysis',
                     value = sanitized_standard_analysis_title())
  })

  ### . build_community_report() makes header + tables ####

  output$comm_report_html <- renderUI({
    req(data_processed())

    header <- report_header_from_ejamit(
      data_processed(), analysis_title = sanitized_analysis_title(),
      site_method = submitted_upload_method()
    )
    validate(need(header$reportable, "Report not available: no reportable results for the selected sites."))
    report_output <- if (header$sitenumber > 0L) {
      data_processed()$results_bysite[header$sitenumber, ]
    } else {
      data_processed()$results_overall
    }
    popstr <- prettyNum(round(report_output$pop, table_rounding_info("pop")), big.mark = ',')
    pkg_relative_path <- function(fpath) {gsub(system.file("", package = "EJAM"), "", fpath)}

    full_page <- build_community_report(

      logo_path      = pkg_relative_path(global_or_param("report_logo")), # use relative path, not full path #  # NULL means default, "" means no logo
      logo_html      = NULL, # this is the report logo, NOT app_logo_html... and gets defined downstream based on logo_path
      report_title   = header$report_title,
      analysis_title = header$analysis_title,
      locationstr    = header$locationstr,
      totalpop       = popstr,

      output_df      = report_output,
      include_ejindexes                = isTRUE(as.logical(input$include_ejindexes)),
      show_ratios_in_report            = isTRUE(as.logical(input$show_ratios_in_report)),
      extratable_show_ratios_in_report = isTRUE(as.logical(input$extratable_show_ratios_in_report)),
      extratable_title                 = input$extratable_title, # above the table, not in the upper left cell
      extratable_title_top_row         = input$extratable_title_top_row,
      extratable_list_of_sections      = global_or_param("default_extratable_list_of_sections"),
      extratable_hide_missing_rows_for = input$extratable_hide_missing_rows_for, # c(names_d_language, names_health),
      flagged_areas_df = data_processed()$results_summarized$flagged_areas, # % of residents with each feature/area type in their blockgroup, vs US and State
      in_shiny = TRUE,
      filename = NULL
    )
    # note this component of report is ready
    download_ready_for_report_header_and_tables(TRUE)

    ## return generated HTML of logo/header plus tables of results overall
    full_page
    # Map, plot, and footer are added later, in UI, in this case
  })
  # end of comm_report_html sent to UI
  #############################################################################  #
  ## * MAP - for report ####
  ############################################ #
  ### report_map ### #

  ## With many sites, the map is built without popups, and the full popup for a site
  ## is built when it is clicked (see the observer below report_map). This keeps the map fast.
  report_map_popups_on_click <- reactive({
    req(data_processed())
    NROW(data_processed()$results_bysite) > map_size_setting("default_max_pts_show_detailed_popups")
  })

  report_map <- reactive({

    validate(need(data_processed(), 'Please run an analysis to see results.'))
    circle_color <- '#000080'
    popup_style <- if (report_map_popups_on_click()) "none" else "auto"

    # if shapefile, merge geometry and create buffer if nonzero buffer is set
    if (submitted_upload_method() == "SHP") {

      # SHP map ------------------------------ #

      map_ejam_plus_shp(
        out = data_processed(),
        shp = isolate(data_uploaded()),  # isolate here and below to avoid re-evaluation when user switches site selection method; shp already has ejam_uniq_id assigned (after which invalid rows were dropped I think)
        radius_buffer = sanitized_radius_now(),
        popup_style = popup_style
      )

    } else { #  not shapefile

      if (!(submitted_upload_method() %in% c('FIPS', 'FIPS_PLACE'))) {

        # LATLON map ------------------------------ #

        popup_labels <- fixcolnames(namesnow = names(data_processed()$results_bysite), oldtype = 'r', newtype = 'shortlabel')
        popup_labels[is.na(popup_labels)] <- names(data_processed()$results_bysite)[is.na(popup_labels)]

        ## similar to previous map but remove controls and only add circles, not circleMarkers

        mapfast(data_processed()$results_bysite,
                radius = submitted_radius_val(),
                launch_browser = FALSE,
                column_names = 'ej', #'all',
                labels = popup_labels, color = circle_color,
                popup_style = popup_style)
      } else {

        # FIPS map - download boundaries then map ------------------------------ #

        req(isolate(data_uploaded()))
        FTYPES <- fipstype(isolate(data_uploaded()))
        if (all(FTYPES %in% c("state", "county", "city", "tract", "blockgroup"))) {

          fips_shapes <- try(shapes_from_fips(isolate(data_uploaded())), silent = TRUE)
          if (inherits(fips_shapes, "try-error")) {
            fips_shapes <- NULL
            shiny::validate('Unable to obtain FIPS Census units boundaries for map')
          }

          if (!is.null(fips_shapes) && any(!sf::st_is_valid(fips_shapes))) {
            fips_shapes <- sf::st_make_valid(fips_shapes)
          }
          if (!is.null(fips_shapes) && nrow(fips_shapes) > 0) {

            if (popup_style == "none") {
              map_shapes_leaflet(fips_shapes, popup_style = "none")
            } else {
              popups <- popup_from_ejscreen(data_processed()$results_bysite) # linkcolnames = sapply(global_or_param("default_reports"), function(x) x$header)
              map_shapes_leaflet(fips_shapes, popup = popups)
            }

          } else {
            #Possible failsafe needed if fips is invalid? Will it get to this stage? Blank map returned
            leaflet::leaflet() %>% leaflet::addTiles() %>% leaflet::fitBounds(-115, 37, -65, 48)
          }

        } else {
          # Not mappable fipstype, return empty map and warning ------------------------------ #

          warning('Cannot map FIPS types other than state, cities, counties, Census tracts, or Census blockgroups currently.')

          leaflet::leaflet(width = if (isTRUE(getOption("shiny.testmode"))) 1000 else NULL) %>%
            leaflet::addTiles() %>%
            leaflet::fitBounds(-115, 37, -65, 48)
        }
      }
    }
  }) # end of report_map

  observe({
    req(report_map())
    # note this component of report is ready (although renderLeaflet() and leafletProxy() might take time?)
    download_ready_for_report_map(TRUE)
  })
  ############## #
  ### output$quick_view_map of report_map() html ### #

  output$quick_view_map <- leaflet::renderLeaflet({
    report_map()
  })

  ## full popup for the one site clicked, when the map was built without popups (many sites).
  ## Each circle, marker, or polygon has its row number in results_bysite as its layerId.
  show_report_map_popup <- function(click) {
    req(report_map_popups_on_click(), click$id)
    i <- suppressWarnings(as.integer(click$id))
    bysite <- data_processed()$results_bysite
    req(!is.na(i), i >= 1, i <= NROW(bysite))
    pop <- popup_from_ejscreen(bysite[i, ], sitenumbers = i) # same as the popups built for a map of fewer sites
    leaflet::leafletProxy("quick_view_map", session) %>%
      leaflet::clearPopups() %>%
      leaflet::addPopups(lng = click$lng, lat = click$lat, popup = pop,
                         options = leaflet::popupOptions(maxHeight = 400, maxWidth = 850))
  }
  observeEvent(input$quick_view_map_shape_click,  {show_report_map_popup(input$quick_view_map_shape_click)})
  observeEvent(input$quick_view_map_marker_click, {show_report_map_popup(input$quick_view_map_marker_click)})
  ############################################ #

  ### leafletProxy()  "an_leaf_map"  ### #

  observe({
    req(orig_leaf_map())
    ## This statement needed to ensure site selection map stops if too many points uploaded
    #req(isTruthy(orig_leaf_map()))
    # Clear shapes AND markers/popups so nothing persists when switching site-selection methods.
    # (The mapclick method adds red center markers via addCircleMarkers(); clearing only shapes would
    # leave those stale markers/popups on the map after switching away from mapclick.)
    leaflet::leafletProxy(mapId = 'an_leaf_map', session) %>%
      leaflet::clearShapes() %>% leaflet::clearMarkers() %>% leaflet::clearPopups()
    rad_buff <- sanitized_radius_now()

    # mapclick map ------------------------------ #
    # draw each clicked point as a radius circle + a small red center marker. The marker carries
    # layerId = ejam_uniq_id so clicking it fires input$an_leaf_map_marker_click$id and the module
    # removes that one point. Reads data_uploaded() + the radius, so it redraws on add/remove/clear
    # and when the radius slider moves.
    if (current_upload_method() == 'mapclick') {
      proxy <- leaflet::leafletProxy(mapId = 'an_leaf_map', session)  # shapes/markers/popups already cleared above
      d <- data_uploaded()
      if (!is.null(d) && NROW(d) > 0) {
        d <- d[!is.na(d$lat) & !is.na(d$lon), , drop = FALSE]
        if (NROW(d) > 0) {
          ids    <- as.character(if ("ejam_uniq_id" %in% names(d)) d$ejam_uniq_id else seq_len(NROW(d)))
          rr     <- if (is.na(rad_buff) || rad_buff <= 0) 0 else rad_buff * meters_per_mile
          labels <- paste0("Point ", seq_len(NROW(d)), ": ", round(d$lat, 5), ", ", round(d$lon, 5),
                           "  (click marker to remove)")
          proxy %>%
            ## radius circles styled to match uploaded-point circles (map_facilities_proxy):
            ## navy, weight 4, default fill opacity. interactive = FALSE so a click inside a circle
            ## passes through to the map and adds a point (delete is only via the red center marker).
            leaflet::addCircles(lng = d$lon, lat = d$lat, radius = rr,
                                color = "#000080", fillColor = "#000080", fill = TRUE, weight = 4,
                                options = leaflet::pathOptions(interactive = FALSE)) %>%
            leaflet::addCircleMarkers(lng = d$lon, lat = d$lat, layerId = ids,
                                radius = 5, color = "red", fillColor = "red", fillOpacity = 1, stroke = FALSE,
                                popup = labels, label = labels)
        }
      }

    # SHP map ------------------------------ #

    } else if ("SHP" %in% current_upload_method()) {
      if (!is.na(rad_buff) && rad_buff > 0) {
        shp_valid <- data_uploaded()[data_uploaded()$valid == T, ] # *** remove this if shapefile_clean() will do it
        d_uploads <- sf::st_buffer(shp_valid, # was "ESRI:102005" but want 4269
                                   dist = units::set_units(rad_buff, "mi"))
        leaflet::leafletProxy(mapId = 'an_leaf_map', session) %>%
          leaflet::addPolygons(data = d_uploads, color = "red")
      }
      d_uploads <- data_uploaded() %>%
        dplyr::select(-any_of(c('valid', 'invalid_msg'))) %>%
        ## st_zm() drops any Z/M dimensions so leaflet gets plain 2-D polygons.
        ## Usually redundant since shapefix() already did it, but shapefile_from_any()
        ## fast-returns an sf object passed to ejamapp(shapefile = ) without calling
        ## shapefix(), so keep this here.
        sf::st_zm()

      # d_uploads has to stay "sf" here (issue #136): map_shapes_leaflet_proxy() calls
      # sf::st_is_empty(), which has no method for the "SpatialPolygonsDataFrame" that
      # sf::as_Spatial() used to make, so it printed a UseMethod("st_geometry") error to the
      # console (inside a try(), so the map still drew). leaflet maps an sf object directly.
      leaflet::leafletProxy(mapId = 'an_leaf_map', session) %>%
        map_shapes_leaflet_proxy(shapes = d_uploads, popup = popup_from_df(d_uploads %>% sf::st_drop_geometry()))

    } else if (current_upload_method() %in% c('FIPS','FIPS_PLACE')) {

      # FIPS map - download boundaries then map ------------------------------ #

      shps <- shapes_from_fips(fips = data_uploaded())

      leaflet::leafletProxy(mapId = 'an_leaf_map', session) %>%
        map_shapes_leaflet_proxy(shapes = shps,popup = popup_from_df(shps %>% sf::st_drop_geometry()))

    } else {

      # latlon map ------------------------------ #

      d_upload <- data_uploaded()
      base_color      <- '#000080'
      circle_color <- base_color
      popup_vec = popup_from_df(d_upload %>%
                                  dplyr::select(-any_of(c('valid', 'invalid_msg'))))
      suppressMessages(
        leaflet::leafletProxy(mapId = 'an_leaf_map', session, data = d_upload) %>%
          map_facilities_proxy(rad = sanitized_radius_now(),
                               highlight = TRUE, #input$an_map_clusters,
                               popup_vec = popup_vec,
                               use_marker_clusters = nrow(d_upload) > map_size_setting("default_max_pts_map_show_unclustered"),
                               clustered = FALSE) # is_clustered())
      )
    }
  }) # end of leafletProxy()  an_leaf_map

  ## crosshair cursor on the map only while the click-to-add ('mapclick') method is selected.
  ## (CSS rule for .mapclick-cursor-on is defined in app_ui.R near the an_leaf_map output.)
  observe({
    if (isTRUE(current_upload_method() == 'mapclick')) {
      shinyjs::addClass(id = 'an_leaf_map', class = 'mapclick-cursor-on')
    } else {
      shinyjs::removeClass(id = 'an_leaf_map', class = 'mapclick-cursor-on')
    }
  })
  #############################################################################  #
  ## * PLOT - for short and long reports (avg person D ratios vs US avg) ####
  ############################################ #

  ###################  #
  ### . report_plot_state ####

  report_plot_state <- reactive({

    req(data_processed())
    if (!is.null(cur_button())) {
      #  1-SITE REPORT BARPLOT - Extract the selected row number from cur_button
      selected_row <- as.numeric(gsub('button_', '', isolate(cur_button())))

      ejam2barplot(
        data_processed(),
        sitenumber = selected_row,
        varnames = c(names_d_ratio_to_state_avg, names_d_subgroups_ratio_to_state_avg),
        main = "Residential Populations at the Analyzed Location \n Compared to State Averages"
      )
    } else {
      # No specific location selected, use a default plot setup (overall results)
      if (input$Custom_title_for_bar_plot_of_indicators == '') {
        # Default plot title
        ejam2barplot(
          data_processed(),
          varnames = c(names_d_ratio_to_state_avg, names_d_subgroups_ratio_to_state_avg),
          main = "Residential Populations at the Analyzed Location \n Compared to State Averages"
        )
      } else {
        # Custom title provided by user
        # Note: This piece may not be needed for state plot
        ejam2barplot(
          data_processed(),
          varnames = c(names_d_ratio_to_state_avg, names_d_subgroups_ratio_to_state_avg),
          main = input$Custom_title_for_bar_plot_of_indicators
        )
      }
    }
  })
  ###################  #
  ### . report_plot ####

  report_plot <- reactive({

    req(data_processed())
    # data_processed() needed for ridgeline or boxplot, and ratio.to.us.d() which is made from data_processed() is needed for boxplots,

    ################## #  BARPLOT
    #### *BARPLOT ####
    if (input$plotkind_1pager == 'bar') {

      # compare / merge with  ejam2barplot() / plot_barplot_ratios() / plot_barplot_ratios_ez() group of functions ***
      # https://exts.ggplot2.tidyverse.org/gallery/

      if (!is.null(cur_button())) {
        # 1-site report barplot
        selected_row <- as.numeric(gsub('button_', '', isolate(cur_button())))
        plot_barplot_ratios_ez(
          out = data_processed(),
          varnames = c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg),
          main = "Residential Populations at the Analyzed Location \n Compared to US Overall",
          single_location = TRUE,
          row_index = selected_row
        )
      } else {
        # general overall barplot (not 1-site)
        if (input$Custom_title_for_bar_plot_of_indicators == '') {
          plot_barplot_ratios_ez(
            out = data_processed(),
            varnames = c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg),
            main = NULL # uses default
          )
        } else {
          #If there is a new title in advanced settings
          plot_barplot_ratios_ez(
            out = data_processed(),
            varnames = c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg),
            main = input$Custom_title_for_bar_plot_of_indicators
          )
        }
      }
      ################## # RIDGELINE PLOT
      ### *RIDGELINE ####
    } else if (input$plotkind_1pager == 'ridgeline') {
      req(data_processed())
      rationames = c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg)
      ratio.to.us.d.bysite <- data_processed()$results_bysite[ ,  c(
        ..rationames
      )]
      plot_ridgeline_ratios(ratio.to.us.d.bysite,
                            main = input$Custom_title_for_bar_plot_of_indicators)
      ################## # BOXPLOT
      #### *BOXPLOTS ####
      # for short report (all sites D ratios vs US avg)
    } else if (input$plotkind_1pager == "box") {
      ejam2boxplot_ratios(ejamitout = data_processed(), radius = sanitized_radius_now(),
                          main = input$Custom_title_for_bar_plot_of_indicators)
    } # box
    ################## #
  })
  observe({
    req(report_plot())
    # note this component of report is ready (although renderPlot() might take time?)
    download_ready_for_report_plot(TRUE)
  })
  ## output: show box/barplot of indicator ratios in html Summary Report #
  output$report_plot_output <- renderPlot({
    report_plot()
  }, width = function() {
    ifelse(isTRUE(getOption("shiny.testmode")), 717, "auto")
  })

  observeEvent(input$results_tabs, {

    if (!is.null(cur_button())) {
      cur_button(NULL)
      # Trigger a re-render of the html summary report's barplot
      output$report_plot_output <- renderPlot({
        report_plot()
      }, width = function() {
        ifelse(isTRUE(getOption("shiny.testmode")), 717, "auto")
      })
    }
  })

  ############################################ #
  # wait until all components of report are ready for download
  # before enabling download button
  observe({
    if (
      download_ready_for_report_header_and_tables() &&
      download_ready_for_report_map() &&
      download_ready_for_report_plot()
      # && download_ready_for_report_footer_version_date() # quick, assume ready
    ) {
      download_button_enable_js(id = 'download_report_multisite')
    }
  })
  ####################################################### #

  #############################################################################  #
  ## * FOOTER ####
  ############################################ #
  output$report_footer_version_date <- renderUI({
    # message(paste0("shinytestmode = ", getOption("shiny.testmode")))
    generate_report_footer(
      footer_version_number = NULL,
      footer_date = date_in_user_timezone(),
      footer_text = NULL, footer_html = NULL # NULL means use defaults
    )
  })
  #############################################################################  #

  if (isTRUE(getOption("shiny.testmode"))) {
    htmlwidgets::setWidgetIdSeed(12345) # ensures consistent element IDs across runs
    set.seed(12345)
  }
  #############################################################################  #

  #. ####
  #############################################################################  #
  # REPORT Multisite - CREATE FILE ####

  ### ejam2report() makes downloadable_file_report_multisite ####

  downloadable_file_report_multisite <- reactive({

    req(data_processed())

    # As soon as new results become available as updated data_processed(),
    # this reactive re-runs, using snapshot of data run at that time
    # so rendering is triggered by new results immediately, not by a download button,
    # so the file is ready sooner for user when they click download button.
    # And isolate() is used to avoid re-rendering if uploaded data or upload method menu changes,
    # so changing anything but the title after running the results
    # will not re-create this file

    analysis_title <- sanitized_analysis_title()

    isolate({

      filename <- create_filename(
        file_desc = 'community report',
        title =  analysis_title,
        buffer_dist = submitted_radius_val(),
        site_method = submitted_upload_method(),
        with_datetime = TRUE,
        ext = '.html'
      )
      filename_fullpath <- file.path(tempdir(), filename)

      if (submitted_upload_method() == 'SHP') {
        shp_for_report <- data_uploaded()
      } else {
        shp_for_report <- NULL
      }
      report_path <- tryCatch(
        ejam2report(
          fileextension = '.html',
          filename = filename_fullpath,
          ejamitout = data_processed(),
          return_html = FALSE,
          site_method = submitted_upload_method(),
          shp = shp_for_report,
          analysis_title =  analysis_title,
          launch_browser = FALSE,
          show_ratios_in_report = isTRUE(as.logical(input$show_ratios_in_report)),
          extratable_show_ratios_in_report = isTRUE(as.logical(input$extratable_show_ratios_in_report)),
          extratable_title = input$extratable_title,
          extratable_title_top_row = input$extratable_title_top_row,
          extratable_list_of_sections = global_or_param("default_extratable_list_of_sections"),
          extratable_hide_missing_rows_for = input$extratable_hide_missing_rows_for,
          logo_path =  global_or_param("report_logo"), # use FULL path for ejam2report() unlike for UI build # app_sys("report/community_report/ejamhex4.png"),   # NULL means default, "" means no logo
          logo_html = NULL, # this is the report logo, NOT app_logo_html... and gets defined downstream based on logo_path
          footer_version_number = NULL,
          footer_date = date_in_user_timezone(),
          footer_text = NULL,
          footer_html = NULL # NULL means use defaults
        ),
        error = function(e) {
          msg <- paste0(
            "downloadable_file_report_multisite(): ejam2report() failed: ",
            conditionMessage(e),
            "\nfilename_fullpath: ", filename_fullpath,
            "\nfile.exists(dirname): ", dir.exists(dirname(filename_fullpath))
          )
          message(msg)
          warning(msg, call. = FALSE)
          #  shiny::validate(msg)
        }
      )
    })
    if (input$testing) {
      cat(paste0('in reactive creating report file, filename created as param is: \n"', filename, '"\n'))
      cat(paste0('in reactive creating report file, report_path created by ejam2report() is: \n"', report_path, '"\n'))
    }
    if (input$testing) {
      cat(paste0('multisite report filename: "', filename, '"\n'))
      cat(paste0('multisite report_path: "', report_path, '"\n'))
      cat(paste0('multisite report exists: ', file.exists(report_path), '\n'))
    }
    if (is.null(report_path) || !nzchar(report_path) || !file.exists(report_path)) {
      msg <- paste0(
        "downloadable_file_report_multisite(): report file missing.",
        "\nreport_path: ", paste0(report_path, collapse = ", ")
      )
      # stop(msg, call. = FALSE)
      shiny::validate(msg)
    }
    report_path
  })
  ##############################################  #
  # REPORT Multisite - DOWNLOAD FILE ####

  ### downloadHandler() ####

  output$download_report_multisite <- downloadHandler(
    filename = function() {
      html_path <- downloadable_file_report_multisite()
      if (isTRUE(input$fileextension %in% "pdf")) { # had been input$format_report_multisite
        sub("\\.html$", ".pdf", basename(html_path))
      } else {
        basename(html_path)
      }
    },
    content = function(file) {
      usage_track("download", kind = "community_report", format = input$fileextension, run_number = usage_run_number) # usage analytics, if on
      html_path <- downloadable_file_report_multisite()

      if (!file.exists(html_path)) {
        msg <- paste0("download_report_multisite: html file does not exist: ", html_path)
        shiny::validate(msg) # validate avoids crashing web app
        # stop(msg, call. = FALSE)
      }

      if (isTRUE(input$fileextension %in% "pdf")) { # had been input$format_report_multisite
        # pdf format was requested
        tryCatch({
          assert_pdf_report_available() # stop() if pagedown/Chrome unavailable
          # create pdf
          pagedown::chrome_print(
            input = html_path,
            output = file,
            options = list(printBackground = TRUE),
            # keep this in step with the ejam2report() PDF path - see pdf_wait_seconds()
            wait = pdf_wait_seconds("print"), timeout = 120, verbose = 0)
        }, error = function(e) {
          showModal(modalDialog(
            title = "PDF not available",
            conditionMessage(e),
            easyClose = TRUE
          ))
          validate(conditionMessage(e))
        })
      } else {
        # html format was requested
        ok <- file.copy(from = html_path, to = file, overwrite = TRUE)
        if (!isTRUE(ok) || !file.exists(file)) {
          msg <- paste0("download_report_multisite: file.copy failed.", "\nfrom: ", html_path, "\nto: ", file)
          shiny::validate(msg)
          # stop(msg, call. = FALSE)
        }
      }

    }
  )
  #############################################################################  #
  # .  ####
  # ______ DETAILED RESULTS, results_bysite _________ ####
  #. ####
  ##############################################  #

  # REPORT on 1-SITE - for DOWNLOAD ####

  ### ejam2report() in 1-site downloadHandler() ####
  # downloadHandler for the modal download button - Almost identical to code above. But content uses temp_file_path

  # Per-site download buttons render locally through ejam2report().

  output$download_report_single_site <- downloadHandler(

    filename = function() {
      location_suffix <- if (!is.null(selected_location_name())) {
        paste0(" - ", selected_location_name())
      } else {
        ""
      }
      create_filename(
        file_desc = paste0('community report', location_suffix),
        title =  sanitized_analysis_title(),
        buffer_dist = submitted_radius_val(),
        site_method = submitted_upload_method(),
        with_datetime = TRUE,
        ext = ifelse(input$fileextension %in% 'pdf', '.pdf', '.html') # had been input$format_report_multisite
      )
    },
    content = function(file) {
      usage_track("download", kind = "single_site_report", format = input$fileextension, run_number = usage_run_number) # usage analytics, if on
      # rather than happening here, a separate observer of the 1-site buttons does the work
      src <- temp_file_path()
      req(src)
      if (!file.exists(src)) {
        msg <- paste0("download_report_single_site: source file does not exist: ", src)
        shiny::validate(msg)
      }
      ok <- file.copy(src, file)
      if (!isTRUE(ok) || !file.exists(file)) {
        msg <- paste0("download_report_single_site: file.copy failed.", "\nfrom: ", src, "\nto: ", file)
        shiny::validate(msg)
      }
    }
  )
  ###############  #
  ### observe 1-site-report buttons ####
  # (1 button per site in the table of sites, to see report or barplot for that site)
  #
  # These handlers render per-site downloads locally; API links are a separate path.

  cur_button <- reactiveVal(NULL)
  temp_file_path <- reactiveVal(NULL)
  selected_location_name <- reactiveVal(NULL)

  observeEvent(
    lapply(
      names(input)[grep("single_site_report_button[0-9]+", names(input))],
      function(name) {
        cur_button(input[[name]])
        input[[name]]
      }), {
        req(data_processed())
        req(cur_button())

        # Call ejam2report() with the sitenumber based on which site's button was clicked
        sitenumber <- as.numeric(gsub('button_','', cur_button()))
        if (input$testing) {cat("Clicked on site #", sitenumber, "for a 1-site report\n")}
        # Get the name of the selected location
        location_name <- data_processed()$results_bysite[sitenumber, "statename"]
        selected_location_name(location_name)

        # Store a temporary file name/path in the reactive value
        fileextension <- ifelse(input$fileextension %in% 'pdf', '.pdf', '.html') # had been input$format_report_multisite
        temp_file <- tempfile(fileext = fileextension)

         # if shapefile was used for analysis, provide it to ejam2report()
        if (submitted_upload_method() == 'SHP') {
          shp_for_report <- data_uploaded()
        } else {
          shp_for_report <- NULL
        }

        report_path <- tryCatch({

          if (fileextension == ".pdf") {
            assert_pdf_report_available()
          }

          ejam2report(

            fileextension = fileextension,
            filename = temp_file,
            ejamitout = data_processed(),
            sitenumber = sitenumber,
            return_html = FALSE,
            site_method = submitted_upload_method(),
            shp = shp_for_report, # NULL or data_uploaded()
            analysis_title =  sanitized_analysis_title(),
            launch_browser = FALSE,
            show_ratios_in_report = isTRUE(as.logical(input$show_ratios_in_report)),
            extratable_show_ratios_in_report = isTRUE(as.logical(input$extratable_show_ratios_in_report)),
            extratable_title = input$extratable_title,
            extratable_title_top_row = input$extratable_title_top_row,
            extratable_list_of_sections = global_or_param("default_extratable_list_of_sections"),
            extratable_hide_missing_rows_for = input$extratable_hide_missing_rows_for,
            logo_path =  global_or_param("report_logo"),
            footer_date = date_in_user_timezone()
          )
        },
        error = function(e) {
          showModal(modalDialog(
            title = "PDF not available",
            conditionMessage(e),
            easyClose = TRUE
          ))
          return(NULL)
        }
        )

        if (is.null(report_path) || !file.exists(report_path)) {
          return() # so the “Download Ready” modal does not show after failure
        }
        temp_file_path(report_path)

        # modal pops up so user can trigger the download
        showModal(modalDialog(
          title = "Download Ready",
          "Your report is ready. Click the button below to download.",
          footer = tagList(
            downloadButton('download_report_single_site', label = 'Download Report'),
            modalButton("Close")
          ),
          easyClose = TRUE,
          size = "m"
        ))
      })
  #############################################################################  #
  #. ####
  ## TABLE of sites for BROWSER ####

  output$interactive_table <- DT::renderDT(server = TRUE, expr = {
    req(data_processed())
    # This also creates the UI buttons for a 1-site report in each row
    x = create_interactive_table(out = data_processed(),

                                 # reports param here controls which URL/report columns to show in this table
                                 #  (among those already created in data_processed() via ejamit() etc.)
                                 #  could change to be an input$ in advanced tab possibly:
                                 reports = global_or_param("default_reports"),
                                 sitereport_download_buttons_show = isTRUE(as.logical(input$sitereport_download_buttons_show)),
                                 sitereport_download_buttons_colname = input$sitereport_download_buttons_colname, # "Download EJAM Report", # for DOWNLOAD BUTTON in each row, to get 1-site reports. could change to be an input$ in advanced tab possibly

                                 ## show the default column subset until the user picks
                                 ## columns in the advanced tab - showing all ~700
                                 ## columns made this table several times slower to appear (#127).
                                 ## length()==0 covers both NULL (picker never rendered)
                                 ## and character(0) (user cleared every selection), since
                                 ## an empty columns_used would mean "all columns"
                                 columns_used = if (length(input$bysite_webtable_colnames) == 0) {
                                   global_or_param("default_bysite_webtable_colnames")
                                 } else {
                                   input$bysite_webtable_colnames
                                 }
    )
    # enable download button only after DT::renderDT
    download_button_enable_js(id = 'download_results_spreadsheet')
    x
  })
  #############################################################################  #
  ### advanced tab UI for picking columns to show in table of sites  ####
  # but note this is not the same as controlling the url report columns defined by default_reports
  output$bysite_webtable_colnames_ui <- renderUI({

    # offer every column the site-by-site table can show, labeled with short names
    # (this had referenced an undefined object and results_overall, but was never
    # reached because the ui used renderUI() instead of uiOutput() - fixed in #491)
    choicevec <- names(testoutput_ejamit_10pts_1miles$results_bysite)
    choicelabels <- fixcolnames(choicevec, 'r', 'short')
    choicelabels[is.na(choicelabels)] <- choicevec[is.na(choicelabels)]

    shiny::selectInput("bysite_webtable_colnames",
                       label = "Columns to show in interactive table",
                       multiple = TRUE,
                       choices = stats::setNames(choicevec, choicelabels),
                       # starts as the default subset; if emptied, the server falls
                       # back to that same default subset
                       selected = global_or_param("default_bysite_webtable_colnames")
    )
  })

  #############################################################################  #
  #. ####
  #_____ALL RESULTS AS EXCEL DOWNLOAD ____ ####
  #. ####

  # SPREADSHEET - CREATE FILE ####

  ## ejam2excel() makes downloadable_file_excel ####

  downloadable_file_excel <- reactive({

    req(downloadable_file_report_multisite())

    # As soon as new results become available as
    #     an updated downloadable_file_report_multisite()
    #     which happens after ananlysis creates an updated version of data_processed(),
    # this reactive re-runs, using snapshot of data run at that time
    # so rendering is triggered by new results immediately, not by a download button,
    # so the file is ready sooner for user when they click download button.
    # And isolate() is used to avoid re-rendering if uploaded data or upload method menu changes,
    # so changing anything but the title after running the results
    # will not re-create this file

    analysis_title <- sanitized_analysis_title()

    isolate({

      filename <- create_filename(
        file_desc = 'results table',
        title =  analysis_title,
        buffer_dist = submitted_radius_val(),
        site_method = submitted_upload_method(),
        with_datetime = TRUE,
        ext = '.xlsx')

      filename_fullpath <- file.path(tempdir(), filename)

      excel_path <- ejam2excel(

        ejamitout = data_processed(),

        fname = filename_fullpath,
        save_now = TRUE,             # ***
        # overwrite
        launchexcel = FALSE,
        interactive_console = FALSE, # not the default of that function
        in.testing = input$testing,
        # updateProgress = updateProgress_xl,    # excel assembly is triggered now by report being finished, not by a button, so does not make sense to show progress - it is sort of in the background

        analysis_title = analysis_title,
        site_method = submitted_upload_method(),

        radius_or_buffer_in_miles = sanitized_radius_now(),
        radius_or_buffer_description = NULL, # radius_or_buffer_description, # the function will figure it out
        buffer_desc = NULL, # "Selected Locations", # the function will figure it out

        # specify columns with URLs/links to 1-site reports, etc.
        reports = global_or_param("default_reports"), # could use here just to limit which report URL columns get saved - if not already created in data_processed() this will not create them!

        # plot
        ok2plot = input$ok2plot,
        report_plot = report_plot(),

        # map
        mapadd = FALSE, # redundant if getting report as a tab since report has map snapshot
        report_map = NULL,

        # polygons
        # shp =  ???

        # html summary report to paste into a tab as static snapshot image
        community_reportadd = TRUE,
        community_html = downloadable_file_report_multisite(),

        ## notes tab, etc. - use defaults:
        notes = NULL
        # custom_tab
        # custom_tab_name
        # ejscreen_ejam_caveat
      )

      excel_path
    })
  })
  #############################################################################  #
  # SPREADSHEET - DOWNLOAD FILE ####

  ## downloadHandler() ####

  output$download_results_spreadsheet <- downloadHandler(
    filename = function() {
      basename(downloadable_file_excel())
    },
    content = function(file) {
      usage_track("download", kind = "results_table", format = "xlsx", run_number = usage_run_number) # usage analytics, if on

      showModal(
        modalDialog(title = 'Downloading',
                    'Downloading Excel file of results... Please wait.',
                    easyClose = FALSE)
      )
      if (input$testing) {
        cat('starting download  \n')
      }
      progress_xl <- shiny::Progress$new(min = 0, max = 1)
      progress_xl$set(value = 0, message = 'Downloading', detail = 'Starting')
      updateProgress_xl <- function(value = NULL, message_detail=NULL, message_main = 'Copying file') {
        if (is.null(value)) { # - If value is NULL, it will move the progress bar 1/5 of the remaining distance.
          value <- progress_xl$getValue()
          value <- value + (progress_xl$getMax() - value) / 5
          message_main = paste0(value*100, '% done')
        }
        progress_xl$set(value = value, message = message_main, detail = message_detail)
      }

      file.copy(from = downloadable_file_excel(), to = file, overwrite = TRUE)

      progress_xl$close()
      removeModal()

    } # end excel download contents

  ) # end download handler
  #############################################################################  #
  #. ####
  #_____ALL RESULTS AS PLOTS in UI ____ ####

  ## *BARPLOTS interactive   ####
  #. ## ##
  # see ?ejam2barplot() in EJAM pkg
  # see notes on   https://exts.ggplot2.tidyverse.org/gallery/

  output$summ_bar_ind_out <- renderUI({
    if (isTRUE(as.logical(input$include_ejindexes))) {
      radioButtons(inputId = 'summ_bar_ind',
                   label = h5('Indicator type'),
                   choiceNames = c('Residential Populations', 'Environmental',
                                   'EJ Index', 'Suppl. EJ Index'), # displayed versions of names
                   choiceValues = c('Demographic', 'Environmental',
                                    'EJ Index', 'Supplementary EJ Index'), # internal versions of name types as found in map_headernames
                   selected = "Environmental")
    } else {
      radioButtons(inputId = 'summ_bar_ind',
                   label = h5('Indicator type'),
                   choiceNames = c('Residential Populations', 'Environmental'),
                   choiceValues = c('Demographic', 'Environmental'),
                   selected = "Environmental")
    }
  })

  output$summ_bar_data <- renderUI({
    req(input$summ_bar_ind)
    if (input$summ_bar_ind == 'Demographic') {
      tagList(
      radioButtons(inputId = 'summ_bar_data',
                   label = 'Data Type',
                   choiceValues = c('ratio',      'raw'),      # no 'pctile' at this time
                   choiceNames  = c('Ratio to US','Raw data'), # no 'Percentile of population' at this time
                   selected = 'ratio'),
      if (isTRUE(as.logical(input$allow_median_in_barplot_indicators))) {
        radioButtons('summ_bar_stat',
                     'Statistic Type',
                     choiceValues = c("avg", "med"),
                     choiceNames = c("Average", "Median"),
                     #inline = TRUE,
                     selected = "avg")
      }
)
    } else if (input$summ_bar_ind == 'Environmental') {
      tagList(
      radioButtons(inputId = 'summ_bar_data',
                   label = 'Data Type',
                   choiceValues = c('ratio',      'raw'),      # no 'pctile' at this time
                   choiceNames  = c('Ratio to US','Raw data'), # no 'Percentile of population' at this time
                   selected = 'ratio'),
      if (isTRUE(as.logical(input$allow_median_in_barplot_indicators))) {
          radioButtons('summ_bar_stat',
                       'Statistic Type',
                       choiceValues = c("avg", "med"),
                       choiceNames = c("Average", "Median"),
                       #inline = TRUE,
                       selected = "avg")
      }
)
    } else if (input$summ_bar_ind == 'EJ Index') {
      radioButtons(inputId = 'summ_bar_data',
                   label = 'Data Type',
                   choiceValues = c('raw'),
                   choiceNames  = c('Percentile'),
                   selected = 'raw')
    }
    else if (input$summ_bar_ind == 'Supplementary EJ Index') {
      radioButtons(inputId = 'summ_bar_data',
                   label = 'Data Type',
                   choiceValues = c('raw'),
                   choiceNames  = c('Percentile'),
                   selected = 'raw')
    }
  })

  output$summ_display_bar <- renderPlot({
    req(data_processed())
    req(input$summ_bar_ind)
    req(input$summ_bar_data)
    ##  if allowing option of median ('med'), use thiS
    if (isTRUE(as.logical(input$allow_median_in_barplot_indicators))) {
      # if (global_or_param("default_allow_median_in_barplot_indicators")) {
      mybarvars.stat <- input$summ_bar_stat
    } else {
      mybarvars.stat <- "avg"
    }
    mybarvars.sumstat <- switch(mybarvars.stat,
                                'med' =  c('Median site analyzed', 'Median person at sites analyzed'),
                                'avg' = c('Average site analyzed', 'Average person at sites analyzed')
    )
    ejam2barplot_indicators(ejamitout = data_processed(),
                            indicator_type = input$summ_bar_ind, # D,E,EJ,EJS
                            data_type = input$summ_bar_data,     # ratio or raw
                            mybarvars.stat = mybarvars.stat, mybarvars.sumstat = mybarvars.sumstat # average or median
    )
  }) # end of summ_display_bar  for barplot
  #############################################################################  #
  ## *HISTOGRAM interactive    ####
  #. ####

  # other plot ideas
  # https://exts.ggplot2.tidyverse.org/gallery/
  current_hist_ind <- reactiveVal(names_d[3]) # initial value, like root_nms not nms?
  observe({
    # if the histogram indicator selection changes, update this reactive keeping track of current selection
    req(input$summ_hist_ind)
    current_hist_ind(input$summ_hist_ind)
  })

  output$summ_hist_ind_out <- renderUI({

    req(input$include_ejindexes)
    req(input$summ_hist_data)

    if (isTRUE(as.logical(input$include_ejindexes))) {

      ## use same root names so dropdown does not reset with other settings changing
      root_nms <-  c(names_d,
                     names_d_subgroups,
                     names_e, names_ej, names_ej_supp)

      if (input$summ_hist_data == 'pctile') {
        nms <-  c(names_d_pctile,
                  names_d_subgroups_pctile,
                  names_e_pctile, names_ej_pctile,
                  names_ej_supp_pctile)

        friendly_nms <- fixcolnames(nms, oldtype = 'r', newtype = 'shortlabel')

      } else if (input$summ_hist_data == 'raw') {
        friendly_nms <- fixcolnames(root_nms, oldtype = 'r', newtype = 'shortlabel')
      }

    } else {

      ## use same root names so dropdown does not reset with other settings changing
      root_nms <- c(names_d,
                    names_d_subgroups,
                    names_e)

      if (input$summ_hist_data == 'pctile') {
        nms <-  c(names_d_pctile, names_d_subgroups_pctile,names_e_pctile)

        friendly_nms <- fixcolnames(nms, oldtype = 'r', newtype = 'shortlabel')

      } else if (input$summ_hist_data == 'raw') {
        nms <-  c(names_d, names_d_subgroups, names_e)
        friendly_nms <- fixcolnames(root_nms, oldtype = 'r', newtype = 'shortlabel')
      }

    }
    selectInput(inputId = 'summ_hist_ind', label = 'Choose indicator',
                choices = setNames(
                  object = root_nms,
                  nm = friendly_nms
                ), # end setNames
                selected = current_hist_ind()
    ) # end selectInput
  })

  output$summ_display_hist <- renderPlot({

    req(data_processed())
    req(input$summ_hist_ind)

    ejam2histogram(ejamitout = data_processed(),  # now can be data.frame, data.table, or whole list of outputs of ejamit()
                   distn_type = input$summ_hist_distn,
                   data_type = input$summ_hist_data,
                   varname = current_hist_ind(),
                   ### other params that could be adjusted by global_defaults if useful later:
                   # pctile.varname = paste0("pctile.",  current_hist_ind()),
                   # popvarname = "pop",
                   # title_people_raw = "Population Weighted Histogram of Raw Indicator Values",
                   # title_people_pctile = "Population Weighted Histogram of US Percentile Values",
                   # title_sites_raw = "Histogram of Raw Indicator Values Across Sites",
                   # title_sites_pctile = "Histogram of US Percentile Indicator Values Across Sites",
                   # ylab_sites = "Number of sites",
                   # ylab_people = "Weighted Density",
                   n_bins = input$summ_hist_bins,
                   sitetype = submitted_upload_method())

  }) # end of summ_display_hist for histogram

  ## format textinput in Full Report tab using current input radius
  output$rg_enter_miles <- renderUI({   #   E.G.,   within 10 miles of

    shiny::textInput(inputId = "rg_enter_miles",
                     label = "Analysis Location:",
                     value = paste0("within ", sanitized_radius_now(),
                                    ' miles of')#,
                     #input$radius_units, " of")
    )
  })

  #############################################################################  #
  { # code folding for long report code chunk
    # ~--------------------------- ###
    # ______ FULL STATIC REPORT (Long Word doc download) _________ ####
    # .  ## ##

    ## code for storing all shiny input values - not used currently
    # observeEvent(input$all_tabs == 'Generate Report',
    #  {
    #    list_of_inputs <- reactiveValuesToList(input)
    #  })
    #############################################################################  #
    ## *downloadHandler() ####

    output$download_report_long <- downloadHandler(
      filename = function() {
        create_filename(file_desc = 'full report',
                        title = sanitized_analysis_title(),
                        buffer_dist = submitted_radius_val(),
                        site_method = submitted_upload_method(),
                        with_datetime = TRUE,
                        ext = '.doc')
      },
      content = function(file) {
        usage_track("download", kind = "written_report", format = "word", run_number = usage_run_number) # usage analytics, if on

        # Copy the report file to a temporary directory before processing it, in
        # case we don't have write permissions to the current working dir (which
        # can happen when deployed).
        tempReport <- file.path(tempdir(), "report.Rmd")
        ## copy Rmd from inst/report to temp folder
        file.copy(from = app_sys('report/written_report/report.Rmd'),  # treats EJAM/inst/ as root
                  to = tempReport, overwrite = TRUE)
        ## pass image and bib files needed for knitting to temp directory
        for (i in list.files(app_sys('report/written_report'), pattern = '.png|.bib')) {   # treats what was in source/EJAM/inst/report/ as installed/EJAM/report/  once pkg is installed
          file.copy(from = app_sys('report/written_report', i),    # source/EJAM/inst/report/ = installed/EJAM/report/
                    to = file.path(tempdir(), i),
                    overwrite = TRUE)
        }

        # Set up parameters to pass to Rmd document -
        #  MAKE SURE all parameter names are used (identical names, and all are there) in these 4 places:
        #  1. input$ ids in app_ui.R, from user, to customize the long report
        #  2. params$ list passed by app_server.R to render the Rmd doc
        #  3. params: accepted in  .Rmd yaml info header
        #  4. params$  as used within body of  .Rmd text inline and in r code blocks.

        isolate({

          # TABLE DEMOG (for long report) ####

          v1_demog_table <- reactive({
            req(data_processed())
            table_gt_from_ejamit_overall(
              data_processed()$results_overall,
              type = 'demog'
            )
          })
          # TABLE ENVT. (for long report) ####

          v1_envt_table <- reactive({
            req(data_processed())
            table_gt_from_ejamit_overall(
              data_processed()$results_overall,
              type = "envt"
            )
          })
          # LONG REPORT PARAMETERS ####

          params <- list(
            testmode = FALSE,

            #------- WHERE was analyzed? (where/ what sector/zones/types of places)

            analysis_title =   sanitized_analysis_title(),
            zonetype =  input$rg_zonetype,
            where = input$rg_enter_miles,
            distance = paste0(sanitized_radius_now(),' miles'), #input$radius_units),
            sectorname_short = input$rg_enter_sites,
            ## allow for either or
            in_the_x_zone = ifelse(nchar(input$in_the_x_zone_enter) > 0,
                                   input$in_the_x_zone_enter,
                                   input$in_the_x_zone),
            facilities_studied = ifelse(nchar(input$facilities_studied_enter) > 0,
                                        input$facilities_studied_enter,
                                        input$facilities_studied),
            ## see newer helper  report_residents_within_xyz()  and code used by ejam2report() ejam2excel() etc.
            within_x_miles_of = paste0("within ", paste0(sanitized_radius_now(),' miles'), " of"), # see https://cli.r-lib.org/articles/pluralization.html
            in_areas_where = paste0(input$in_areas_where, ' ', input$in_areas_where_enter),
            risks_are_x = input$risks_are_x,
            source_of_latlons = input$source_of_latlons,
            sitecount = sum(data_processed()$results_bysite$valid %in% TRUE), # only sites with results (issue #801)

            #------- RESULTS (tables and map and plots)

            total_pop  = prettyNum( total_pop(), big.mark = ","),
            results =  data_processed(),  # do we need to pass the entire table? may want to use it in appendices, etc.
            results_formatted =  table_tall_from_overall(data_processed()$results_overall, data_processed()$longnames),
            map =  report_map(),
            # map_placeholder_png =                 "map_placeholder.png",
            envt_table =  v1_envt_table(),
            # envt_table_placeholder_png =   "envt_table_placeholder.png",
            # envt_table_placeholder_rda =   "envt_table_placeholder.rda",
            demog_table = v1_demog_table(),
            # demog_table_placeholder_png = "demog_table_placeholder.png",
            # demog_table_placeholder_rda = "demog_table_placeholder.rda",
            boxplot =     report_plot(), # actually a barplot
            ## also note  report_plot_state()
            # boxplot_placeholder_png =         "boxplot_placeholder.png",
            # barplot= NA
            # barplot_placeholder_png =         "barplot_placeholder.png",

            #------- TEXT PHRASES DESCRIBING AND INTERPRETING RESULT

            demog_how_elevated = input$demog_how_elevated,
            envt_how_elevated = input$envt_how_elevated,
            demog_high_at_what_share_of_sites = input$demog_high_at_what_share_of_sites,
            envt_high_at_what_share_of_sites = input$envt_high_at_what_share_of_sites,
            conclusion1 = input$conclusion1,
            conclusion2 = input$conclusion2,
            conclusion3 = input$conclusion3,

            #------- METHODS, AUTHORS, ETC.

            authorname1     = input$rg_author_name,
            authoremail1    = input$rg_author_email,
            coauthor_names  = input$coauthor_names,
            coauthor_emails = input$coauthor_emails,
            fundingsource   = input$fundingsource,   # need to add input
            acs_version =  acs_version_global,
            ejscreen_version =  ejscreen_version_global
          )
        })
        # [TEMPORARILY SAVE PARAMS FOR TEST ING] ## ##
        # if (input$testing) {saveRDS(params, file = "./inst/testparams.RDS")} ################################ TEMPORARILY SAVE PARAMS FOR TESTING# #

        # Knit report to Word Doc ## ##
        # Knit the document, passing in the `params` list, and eval it in a
        # child of the global environment (this isolates the code in the document
        # from the code in this app).

        rmarkdown::render(tempReport, output_format = 'word_document',
                          output_file = file,
                          params = params,
                          envir = new.env(parent = globalenv()),
                          intermediates_dir = tempdir()
        )
      } # end of download function
    ) # end of long report download handler
  } # end of code folding for long report chunk

} # end of app_server
