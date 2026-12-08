#' Summarize environmental and residential population indicators at each location and overall
#'
#' @description Used by ejamit() and the shiny app to summarize blockgroups scores at each site and overall,
#'   as a key intermediate step in the overall analysis provided by ejamit().
#'
#' @details
#' [getblocksnearby()] (or related functions for fips or shapefiles) and
#'   [doaggregate()] are the two key functions that run [ejamit()].
#'
#'   [doaggregate()] takes a set of sites like facilities and the
#'   set of blocks that are near each,
#'   combines those with indicator scores for blockgroups, and
#'   aggregates the numbers within each place and across all overall.
#'
#'   Also see [getblocksnearbyviaQuadTree()]
#'
#'   [doaggregate()] is the code run after [getblocksnearby()] (or a related function for
#'   polygons or FIPS Census units) has identified which blocks are nearby.
#'
#'   [doaggregate()] aggregates the blockgroup scores to create a summary of each indicator,
#'    as a raw score and US percentile and State percentile,
#'    in each buffer (i.e., near each facility):
#'
#'    - **SUMS OF COUNTS**: for population count, or number of households or Hispanics, etc.
#'
#'    - **POPULATION-WEIGHTED MEANS**: for  Environmental indicators, but also any percentage indicator
#'      for which the universe (denominator) is population count (rather than households, persons age 25up, etc.)
#'
#'        ***Summary Indexes**:* The pop wtd mean of Summary Index raw scores.
#'
#'    - **CALCULATED BY FORMULA**: Buffer or overall score calculated as weighted mean of percentages, where the weights are
#'          the correct denominator like count of those for whom the poverty ratio is known.
#'
#'    - **LOOKED UP**: Aggregated scores are converted into percentile terms via lookup tables (US or State version).
#'
#'   This function requires the following datasets:
#'
#'    - [blockwts]: table in [data.table](https://r-datatable.com) format with these columns: blockid , bgid, blockwt
#'
#'    - [quaddata] table in [data.table](https://r-datatable.com) format used to create localtree, a quad tree index of block points
#'      (and localtree that is created when package is loaded)
#'
#'    - [blockgroupstats] - A table in [data.table](https://r-datatable.com) format (such as EJScreen residential population and environmental data by blockgroup)
#'
#' @details  # **Identification of nearby residents -- methodology:** ####################################################################
#'
#' EJAM uses the same approach as EJScreen does to identify the count and residential population of nearby residents,
#' so EJScreen technical documentation should be consulted on the approach,
#' at \Sexpr[stage=render,results=rd]{paste0("\\\\href{", EJAM::url_package("docs"), "/articles/technical-information-and-data-downloads.html}{EJScreen Technical Info}")}
#' or [as archived](https://web.archive.org/web/20250118072723/https://www.epa.gov/ejscreen/technical-information-and-data-downloads "EJScreen Technical Info").
#' EJAM implements that approach using faster code and data formats, but it
#' still uses the same high-resolution approach as described in EJScreen documentation
#' and summarized below.
#'
#' The identification of nearby residents is currently done in a way that includes all 2020 Census blocks whose
#' "internal point" (a lat/lon provided by the Census Bureau) is within the specified distance of the facility point.
#' This is taken from the EJScreen block weights file, but can also be independently calculated.
#'
#' The summary or aggregation or "rollup" within the buffer is done by calculating the
#' population-weighted average blockgroup score among all the people residing in the buffer.
#' The weighting is by population count for variables that are fractions of population,
#' but other denominators and weights (e.g., households count) are used as appropriate,
#' as explained in EJScreen technical documentation on the formulas, and
#' replicated by formulas used in EJAM functions such as doaggregate().
#'
#' Since the blockgroup population counts are from American Community Survey (ACS) estimates,
#' but the block population counts are from a decennial census, the totals for a blockgroup differ.
#' The amount each partial blockgroup contributes to the buffer's overall score is based on
#' the estimated number of residents from that blockgroup who are in the buffer.
#' This is based on the fraction of the blockgroup population that is estimated to be in the buffer,
#' and that fraction is calculated as the fraction of the blockgroup's decennial census block population
#' that is in the census blocks inside the buffer.
#'
#' A given block is considered entirely inside or entirely outside the buffer,
#' and those are used to more accurately estimate what fraction of a given blockgroup's
#' population is inside the buffer. This is more accurate and faster than areal apportionment of blockgroups.
#' Census blocks are generally so small relative to typical buffers that this is very accurate -
#' it is least accurate if a very small buffer distance is specified
#' in an extremely low density rural area where a block can be geographically large.
#' Although it is rarely if ever a significant issue (for reasonable, useful buffer sizes),
#' an even more accurate approach in those cases might be either areal apportionment of blocks,
#' which is very slow and assumes residents are evenly spread out across the full block's area,
#' or else an approach that uses higher resolution estimates of residential locations than even
#' the Decennial census blocks can provide, such as a dasymetric map approach.
#'
#' @details  # **Counts of overlapping sites, and of sites at or near residents:** ####################################################################
#'
#' Several columns count how many of the analyzed sites the residents are at or near.
#' A resident is "at or near" a site if the internal point of the resident's Census block is
#' within the radius of a site point, or inside a site that is a polygon or Census unit
#' (or inside the buffer added around it, if any).
#' Only an analysis of points with a radius, or of buffered polygons or Census units, finds residents near a site.
#' For a polygon or Census unit with no buffer, "at or near" means only inside it.
#'
#'  - `sitecount_avg`: How many analyzed sites the average resident is at or near (a population-weighted average).
#'    It counts this site too, so 1 means no resident here is at or near any other analyzed site.
#'
#'  - `sitecount_max`: The most analyzed sites that any one Census block here is at or near, counting this site.
#'    For a single site, 2 means that some blocks here are also at or near 1 other analyzed site.
#'
#'  - `sitecount_unique`: For a single site, this site plus every other analyzed site that shares residents with it,
#'    so it always equals `sitecount_overlapping + 1`.
#'    In the overall results, the number of analyzed sites that have any Census blocks at or near them.
#'
#'  - `sitecount_overlapping`: explained just below.
#'
#' **`sitecount_overlapping` in the overall results** of a multisite analysis means
#' "At (or near) how many of the analyzed sites are any of the residents at (or near) more than just one of the analyzed sites?"
#' or in other words, "How many of the analyzed sites overlap with another analyzed site in their residents,
#' in the sense of sharing any block centroids?"
#'
#' **`sitecount_overlapping` for a single site** means
#' "How many other unique analyzed sites overlap with this site in their residents,
#' in the sense of sharing any block centroids?
#' Note that this total (e.g., 2 others overlap with this site) can be larger than
#' the maximum count of other sites at or near any one resident (e.g., have up to 1 other site at or near them),
#' since some residents at this site may be at or near one other site while other residents here
#' may be at or near a different other site, for a collective total of 2 other sites."
#'
#' If being at or near the analyzed sites is an indication of "impacts"
#' (e.g., potential environmental stressors like sources of pollutant exposure or risk),
#' these counts of other sites at or near residents are an indication of cumulative impacts.
#' In other words, the numbers reveal places where residents actually have
#' two or more of these sites at or near their residence.
#'
#' Only blocks with residents count as shared. Two sites that share only blocks with no residents
#' do not count as overlapping, although `sitecount_max` does count those blocks.
#' The "block centroid" here is the internal point that the Census Bureau provides for each block.
#' For Census units such as counties or states, units that contain any of the same residents
#' overlap, such as a county and the state it is in.
#'
#' @details  # **Distance to closest site:** ####################################################################
#'
#' How distance is defined depends on the type of analysis:
#'
#'  - **Points with a radius:** the straight-line distance from the site point to the internal point
#'    of each Census block within the radius.
#'
#'  - **Polygons or Census units (FIPS codes), with or without an added buffer:** no distance is measured.
#'    Every Census block whose internal point is inside the polygon or Census unit, or inside its buffer,
#'    gets a distance of 0. So `distance_min` and `distance_min_avgperson` are 0 and say nothing about proximity.
#'    Residents in an added buffer also get 0, not their distance from the edge of the polygon or Census unit.
#'
#' For an analysis of points with a radius,
#' "Distance to closest site" (`distance_min`) is calculated as the minimum distance from any resident
#' (actually from their block's internal point) to the analyzed site.
#' For a single site, it is the distance from that site to the closest resident analyzed there.
#' In the overall results, it is the shortest distance from any resident to any of the analyzed sites.
#' It is meant to indicate approximately how close the sites are to at least some residents.
#' The exact distance from some residences will be even shorter than the estimate, and longer from others.
#' Since the distance is measured from Census block points not every individual residence,
#' (& to site points, for sites defined that way), it is an approximation.
#' The approximation becomes less realistic for shorter distances at larger sites or larger census blocks.
#' Actual sites and residences and their Census blocks are, of course, not actual points,
#' so any reported distance that is not much larger than the size of the residential Census block
#' or the analyzed site should be interpreted very cautiously.
#' This is true for all the reported distances but is especially relevant for a "minimum" distance indicator.
#'
#' Only Census blocks where people live count, so `distance_min` is blank for a site where no one lives.
#'
#'
#' @param sites2blocks table in [data.table](https://r-datatable.com) format,
#'   of distances in miles between all sites (facilities) and
#'   nearby Census block internal points, with columns
#'   ejam_uniq_id, blockid, distance, blockwt, bgid, and sometimes others,
#'   created by functions that find blocks in or near specified sites,
#'   such as these examples:
#'   ```
#'   s2b_latlon <- getblocksnearby(testpoints_10, radius=1) # same as [testoutput_getblocksnearby_10pts_1miles]
#'   s2b_fips   <- getblocksnearby_from_fips(testinput_fips_counties)
#'   s2b_shp    <- get_blockpoints_in_shape(testshapes_2)$pts # notice the $pts here
#'   ```
#'
#' @param sites2states_or_latlon data.table or just data.frame,
#'   with columns ejam_uniq_id (each unique one in sites2blocks) and
#'   ST (2-character State abbreviation) or lat and lon
#' @param radius Optional radius in miles to limit analysis to. By default this function uses
#'   all the distances that were provided in the output of getblocksnearby(),
#'   and reports radius estimated as rounded max of distance values in inputs to doaggregate.
#'   But there may be cases where you want to run getblocksnearby() once for 10 miles, say,
#'   on a very long list of sites (1,000 or more, say), and then get summary results for
#'   1, 3, 5, and 10 miles without having to redo the getblocksnearby() part for each radius.
#'   This lets you just run getblocksnearby() once for the largest radius, and then query those
#'   results to get doaggregate() to summarize at any distance that is less than or equal to the
#'   original radius analyzed by getblocksnearby().
#' @param countcols character vector of names of variables  to aggregate within a buffer
#'   using a sum of counts, like, for example, the number of people for whom a
#'   poverty ratio is known, the count of which is the exact denominator needed
#'   to correctly calculate percent low income.
#' @param wtdmeancols character vector of names of variables to aggregate within a buffer
#'   using a population weighted mean or other type of weighted mean.
#' @param calculatedcols character vector of names of variables to aggregate within a buffer
#'   using formulas that have to be specified. currently calculatedcols is not used at all.
#' @param calctype_maxbg character vector of names of variables to aggregate within a buffer
#'   using max() of all blockgroup-level values.
#' @param calctype_minbg character vector of names of variables to aggregate within a buffer
#'   using min() of all blockgroup-level values.
#' @param subgroups_type Optional (uses default). Set this to
#'   "nh" for non-hispanic race subgroups as in Non-Hispanic White Alone, nhwa and others in names_d_subgroups_nh;
#'   "alone" for EJScreen v2.2 style race subgroups as in    White Alone, wa and others in names_d_subgroups_alone;
#'   "both" for both versions. Possibly another option is "original" or "default" but work in progress.
#' @param include_ejindexes whether to calculate Summary Indexes and return that information
#' @param calculate_ratios whether to calculate and return ratio of each indicator to its US and State overall mean
#' @param extra_demog if should include extra indicators from EJScreen report,
#'    on language, more age groups, sex, percent with disability, poverty, etc.
#' @param need_proximityscore whether to calculate proximity scores (may not be implemented yet)
#' @param infer_sitepoints set to TRUE to try to infer the lat,lon of each site around which the blocks in sites2blocks were found.
#'   lat,lon of each site will be approximated as average of nearby blocks, although a more accurate slower way would
#'   be to use reported distance of each of 3 of the furthest block points and triangulate
#' @param called_by_ejamit Set to TRUE by ejamit() to suppress some outputs even if ejamit(silentinteractive = FALSE)
#' @param updateProgress progress bar function used for shiny app
#' @param silentinteractive Set to TRUE to see results in RStudio console.
#'   Set to FALSE to prevent long output showing in console in RStudio when in interactive mode
#' @param testing used while testing this function
#' @param showdrinkingwater T/F whether to include drinking water indicator values or display as NA. Defaults to TRUE.
#' @param showpctowned T/f whether to include percent owner-occupied units indicator values or display as NA. Defaults to TRUE.
#' @param copy_sites2blocks Optional, default TRUE, so the sites2blocks table passed here is not
#'   modified. doaggregate() adds columns to and re-sorts sites2blocks, so by default it first makes
#'   a copy, which needs as much memory as sites2blocks itself (gigabytes in a very large analysis).
#'   Set to FALSE to skip that copy when the caller will not reuse sites2blocks,
#'   as [ejamit()] does. Columns are only added and rows re-sorted; values are not changed.
#' @param ... more to pass to another function (may not be implemented yet)
#' @seealso [ejamit]   [getblocksnearby()]
#'
#' @examples
#' EJAM:::structure.of.output.list(testoutput_doaggregate_10pts_1miles)
#'
#' x = testoutput_doaggregate_10pts_1miles
#' names(x)
#' ejam2barplot(x)
#'
#' @return list with named elements:
#'
#'   * **`results_overall`**   one row table in [data.table](https://r-datatable.com) format, like results_bysite, but just one row with
#'     aggregated results for all unique residents.
#'
#'   * **`results_bysite`**   results for individual sites (buffers) - a table in [data.table](https://r-datatable.com) format, of results,
#'     one row per ejam_uniq_id, one column per indicator
#'
#'   * **results_bybg_people**  results for each blockgroup, to allow for showing the distribution of each
#'      indicator across everyone within each residential population group. table in [data.table](https://r-datatable.com) format.
#'
#'   * **longnames**  descriptive long names for the indicators in the above outputs
#'
#'   * **count_of_blocks_near_multiple_sites**  additional detail
#'
#'   Also see outputs of [ejamit()] which are similar but provide additional info.
#'
#' @import data.table
#'
#' @export
#'
doaggregate <- function(sites2blocks, sites2states_or_latlon=NA,
                        radius=NULL,
                        countcols=NULL, wtdmeancols=NULL, calculatedcols=NULL, calctype_maxbg=NULL, calctype_minbg=NULL,
                        subgroups_type='nh',
                        include_ejindexes=FALSE, calculate_ratios = TRUE,
                        extra_demog=TRUE, need_proximityscore=FALSE,
                        infer_sitepoints=FALSE,
                        called_by_ejamit=FALSE, updateProgress = NULL,
                        silentinteractive=TRUE, testing=FALSE,
                        showdrinkingwater = TRUE,
                        showpctowned = TRUE,
                        copy_sites2blocks = TRUE,
                        ...) {
  ###################################################### #
  if (is.function(updateProgress)) {start_time <- Sys.time()}

  # VALIDATE INPUTS ####
  ###################################################### #
  ## validate sites2blocks ####

  if (!is.data.frame(sites2blocks)) {
    warning("sites2blocks must be a data.frame or data.table/data.frame")
    return(NULL)
  }
  if (NROW(sites2blocks) == 0) {
    warning('sites2blocks information passed to doaggregate() is empty, so no results will be returned')
    return(NULL)
  }
  # ensure it has ID columns needed
  if (any(!(c('ejam_uniq_id', 'blockid' ) %in% names(sites2blocks)))) {
    warning("sites2blocks must contain columns named ejam_uniq_id, blockid, and should have distance")
    return(NULL)
  }
  # setDT(copy() -- avoid altering input data tables by reference in the calling environment, even though copy() slows it down ***
  if (copy_sites2blocks) sites2blocks <- data.table::copy(sites2blocks)
  # ensure sites2blocks is a data.table
  if (!data.table::is.data.table(sites2blocks)) {
    data.table::setDT(sites2blocks)
  }
  if (!("distance" %in% names(sites2blocks))) {
    warning("sites2blocks should contain a column named distance; since that is missing, now will set distance to NA which may not make sense for some types of analysis")
    sites2blocks[, distance := NA_real_]
  }
  if ("bgid" %in% names(sites2blocks) && "bgid" %in% names(blockgroupstats)) {
    supported_bgids <- unique(blockgroupstats$bgid[!is.na(blockgroupstats$bgid)])
    unsupported_rows <- which(is.na(sites2blocks$bgid) | !(sites2blocks$bgid %in% supported_bgids))

    if (length(unsupported_rows) > 0) {
      unsupported <- data.table::copy(sites2blocks[unsupported_rows])
      unsupported_bgids <- unique(stats::na.omit(unsupported$bgid))
      unsupported_blockids <- unique(stats::na.omit(unsupported$blockid))
      affected_ids <- unique(stats::na.omit(unsupported$ejam_uniq_id))

      bg_lookup <- NULL
      if (!exists("bgid2fips", inherits = TRUE)) {
        suppressWarnings(suppressMessages(
          try(dataload_dynamic("bgid2fips", silent = TRUE), silent = TRUE)
        ))
      }
      if (exists("bgid2fips", inherits = TRUE)) {
        bg_lookup <- try(data.table::as.data.table(get("bgid2fips", inherits = TRUE)), silent = TRUE)
        if (inherits(bg_lookup, "try-error") || !all(c("bgid", "bgfips") %in% names(bg_lookup))) {
          bg_lookup <- NULL
        }
      }

      if (!is.null(bg_lookup)) {
        unsupported <- merge(
          unsupported,
          unique(bg_lookup[bgid %in% unsupported_bgids, .(bgid, bgfips)]),
          by = "bgid",
          all.x = TRUE,
          sort = FALSE
        )
      } else if (!("bgfips" %in% names(unsupported))) {
        unsupported[, bgfips := NA_character_]
      }
      unsupported[, state := fips2state_abbrev(substr(bgfips, 1, 2))]
      unsupported[is.na(state), state := "unknown"]
      state_counts <- unsupported[, .(
        unsupported_blockgroups = collapse::fnunique(bgid[!is.na(bgid)]),
        unsupported_blocks = collapse::fnunique(blockid[!is.na(blockid)]),
        unsupported_block_rows = .N
      ), by = state]
      state_text <- paste(
        paste0(
          state_counts$state,
          " (", state_counts$unsupported_blockgroups, " BGs, ",
          state_counts$unsupported_blocks, " blocks, ",
          state_counts$unsupported_block_rows, " rows)"
        ),
        collapse = "; "
      )
      bg_example <- paste(utils::head(stats::na.omit(unique(unsupported$bgid)), 6), collapse = ", ")
      bgfips_example <- paste(utils::head(stats::na.omit(unique(unsupported$bgfips)), 6), collapse = ", ")
      affected_text <- paste(utils::head(affected_ids, 20), collapse = ", ")

      message(
        "Dropping ", length(unsupported_rows), " block row",
        if (length(unsupported_rows) == 1) "" else "s",
        " from ", length(unsupported_bgids), " unsupported blockgroup",
        if (length(unsupported_bgids) == 1) "" else "s",
        " not found in blockgroupstats before aggregation. ",
        "Unsupported blocks: ", length(unsupported_blockids), ". ",
        "Affected ejam_uniq_id count: ", length(affected_ids), "; values: ", affected_text, ". ",
        "States: ", state_text, ". ",
        "Example bgid: ", bg_example,
        if (nzchar(bgfips_example)) paste0(". Example bgfips: ", bgfips_example) else ""
      )

      sites2blocks <- sites2blocks[-unsupported_rows]
      if (NROW(sites2blocks) == 0) {
        message("No block rows remain after dropping unsupported blockgroups; no results will be returned.")
        return(NULL)
      }
    }
  }
  ###################################################### #
  ## validate sites2states_or_latlon ####

  if (missing(sites2states_or_latlon)) {
    # this case was handled later when checking which state each site is in, but create it here to let code validate sort orders
    # but note later misssing() will always FALSE
    sites2states_or_latlon <- data.table(ejam_uniq_id = unique(sites2blocks$ejam_uniq_id))
  }
  if (!is.data.frame(sites2states_or_latlon)) {
    warning("sites2states_or_latlon must be a data.frame or data.table/data.frame, if specified")
    return(NULL)
  }
  if (!("ejam_uniq_id" %in% colnames(sites2states_or_latlon))) {
    message("ejam_uniq_id not found in sites2states_or_latlon, so assumed they are in order 1:N")
    sites2states_or_latlon$ejam_uniq_id <- 1:NROW(sites2states_or_latlon)
  }
  if (NROW(sites2states_or_latlon) < length(unique(sites2blocks$ejam_uniq_id))) {
    warning("sites2states_or_latlon should but does not have all the unique ejam_uniq_id found in sites2blocks!")
  }
  # setDT(copy() -- avoid altering input data tables by reference in the calling environment, even though copy() slows it down ***
  sites2states_or_latlon <- data.table::copy(sites2states_or_latlon)
  if (!data.table::is.data.table(sites2states_or_latlon)) {
    data.table::setDT(sites2states_or_latlon)
  }
  ###################################################### #
  ## What State is each site in? (1st step) ####
  # create sites2blocks table based on sites2states_or_latlon table

  if (!(1 == length(names(sites2states_or_latlon)) && "ejam_uniq_id" %in% names(sites2states_or_latlon))) {
    sites2states <- state_per_site_for_doaggregate(s2b = sites2blocks, s2st = sites2states_or_latlon)
    # can use ST, fips, block's parent bgid, then site latlon.
  } else {
    # This happens only if it was missing, i.e., not passed to doaggregate().
    # This case never arises if using shiny app  or ejamit( at least for latlon, not fips or shp cases ) !!
    # This is only an edge case where RStudio user had run getblocksnearby(), get_blockpoints_in_shape(), or  getblocksnearby_from_fips() and has sites2blocks but
    # then tried to run doaggregate() without providing the original points (or fips or shp) that had been used to create sites2blocks.
    # In this edge case, we can just stop() .. or
    #   else must figure out ST based on sites2blocks, which means inferring ST of each site from the blocks near it:
    # 1) for the sites2blocks$ejam_uniq_id values where ALL nearby blocks are from the same state, just use that ST.
    # 2) for the rest (sites2blocks$ejam_uniq_id values that are multistate),
    #       - first get the latlon values of the nearby blocks
    #       - use the block latlon values and distances from site to estimate where the site latlon must have been.

    ## But For now, Approximate for multistate sites by using the nearest block's state:
    # use nearest 1 block's state, which is often but not always right if near state line,
    # but in shapefiles case of a polygon covering 2 states has no distance so just whatever happens to be 1st block in list there,
    # (or could use polygon centroid).
    # And multistate site never arises for non-city FIPS case (state, county, tract, or blockgroup fips is always just a single state,
    # but possibly some sites where fipstype() is "city" might span 2 states - probably rare).
    cat(' *** For now, if sites2states_or_latlon is not provided to doaggregate(),
        for circles covering 2 states, it will use state of nearest block,
        and for Shapefiles spanning 2 States, will just use 1 of the States -
        not selected by area or population, but just whatever happens to be first in the table.
        This should only arise if not in shiny app and not using ejamit() and
        sites2states_or_latlon was not provided to doaggregate() \n')

    # single-state case (or at least block centroids are all in 1 state, which is what matters, even if actual shape covers a bit of an adjacent state -- that does not matter since we dont use any data except via the block points)
    sites2states <- state_from_s2b_bysite(sites2blocks) # works for single-state sites only, NA otherwise
    # multistate case
    multistate_ids <- sites2states$ejam_uniq_id[is.na(sites2states$ST)]
    others <- state_from_nearest_block_bysite(sites2blocks[ejam_uniq_id %in% multistate_ids, ]) # uses bgid to get ST
    # returns data.table with cols ejam_uniq_id,ST and one row per unique id
    ## join those but should replace only one with multistate_ids -- match() returns only the first match, as needed.
    sites2states$ST[is.na(sites2states$ST)] <- others$ST[match(sites2states$ejam_uniq_id[is.na(sites2states$ST)], others$ejam_uniq_id)]
  }
  ###################################################### #

  # NOTE ORIGINAL SORT ORDER OF SITES ####

  # (and this also means it does not matter if ejam_uniq_id is 1:NROW() or is fips)
  # But if sites2states_or_latlon has different sort than sites2blocks, which to use?
  # If both are sorted the same (just looking at those with blocks, ie in s2b at all),
  # keep that order (and ignore what ejam_uniq_id is, 1:N or fips)
  shared_ids = intersect(unique(sites2blocks$ejam_uniq_id), sites2states_or_latlon$ejam_uniq_id)
  if (all.equal(
    unique(sites2blocks$ejam_uniq_id),
    shared_ids
    )) {
    original_order <- data.table(n = 1:length(unique(sites2blocks$ejam_uniq_id)), ejam_uniq_id = unique(sites2blocks$ejam_uniq_id))
  } else {
    # If sorts differ, but one is sorted on ascending value of ejam_uniq_id, use that and ignore what ejam_uniq_id is (fips vs 1:N)
    if (all.equal(
      sort(shared_ids),
      shared_ids
      )) {
      original_order <- data.table(n = 1:length(unique(sites2blocks$ejam_uniq_id)),
                                   ejam_uniq_id = unique(sites2blocks$ejam_uniq_id))
    } else {
      if (all.equal(
        sort((sites2states_or_latlon$ejam_uniq_id)),
        sites2states_or_latlon$ejam_uniq_id
        ))  {
        original_order <- data.table(n = 1:length(unique(sites2states_or_latlon$ejam_uniq_id)),
                                     ejam_uniq_id = unique(sites2states_or_latlon$ejam_uniq_id))
      } else {
        # If sorts differ and neither is sorted on ascending ejam_uniq_id, then if both have the exact same set of values (no invalid sites with 0 blocks) just sort both on that and use result.
        if (setequal(sites2blocks$ejam_uniq_id, sites2states_or_latlon$ejam_uniq_id)) {
          # maybe dont bother sorting here? but if we do, we could use setorder() if it is already confirmed to be a data.table
          sites2blocks <- sites2blocks[order(sites2blocks$ejam_uniq_id), ]
          sites2states_or_latlon <- sites2states_or_latlon[order(sites2states_or_latlon$ejam_uniq_id),]
          original_order <- data.table(n = 1:length(unique(sites2blocks$ejam_uniq_id)),
                                       ejam_uniq_id = unique(sites2blocks$ejam_uniq_id))
        } else {
          # If all else fails ie they are not even setequal() then use current order of sites2blocks$ejam_uniq_id (do not re-sort it)
          original_order <- data.table(n = 1:length(unique(sites2blocks$ejam_uniq_id)),
                                       ejam_uniq_id = unique(sites2blocks$ejam_uniq_id))
        }
      }
    }
  }
  ###################################################### #

  setkey(sites2blocks, ejam_uniq_id, blockid, distance) # how long would this take? ***
  setkey(sites2states_or_latlon, ejam_uniq_id)
  ##
  ## do we want to set a key here to speed up joining, grouping, and subsetting?
  ## setkey sorts by reference, but we have retained original order already
  ## note all NA values (e.g., in distance) get sorted as first
  ## also see setkey(sites2blocks, blockid, ejam_uniq_id, distance), setindex(), and setorder(),
  # setkeyv(sites2blocks, c("blockid", "ejam_uniq_id", "distance")

  ###################################################### #

  ## validate DISTANCES and RADIUS ####

  #  Try to clean and/or infer and/or limit what the radius was meant to be or will be limited to for reporting here
  # *** revisit this section - if user picks radius < max getblocksnearby() reports, should we also restrict reported and filtered radius to the inferred radius??

  if (!("distance" %in% names(sites2blocks))) {
    warning("distance should be a column in sites2blocks passed to doaggregate but was missing, so distances set to zero")
    sites2blocks$distance <- 0 # just to have a value but not sure results make sense in this unlikely case except if using polygons or fips and somehow getblocksnearby_from_fips() failed to add distance = 0 as a column
  }
  if (all(na.omit( sites2blocks$distance) == 0)) {
    # seems like they must have used getblocksnearby_from_fips() to do query on block points within certain FIPS or polygons, not circular buffers using radius
    # so set radius here to 0 , and anyway it will not restrict analysis to distances <= any particular radius
    # Earlier step, in getblocksnearbyviaQuadTree, it would have adjusted small distances based on effective radius of block.
    # But here a distance of zero is OK, since we are modeling simple presence of people in a zone (a block, etc.), without proximity to any site point.
    # Some stats or plots analyzing proximity (i.e., 1/distance) will not work, but they are not supposed to work for an analysis where distance is not an issue.
    radius <- 0
  } else {

    if (missing(radius) || is.null(radius) || is.na(radius) || (length(radius) != 1) || (!is.numeric(radius)) || (radius < 0)) {
      if (!is.numeric(sites2blocks$distance)) {
        warning('Values found in sites2blocks$distance were not but must be numeric - doaggregate() will treat them as zero values')
        radius <- 0
      } else {
        warning('radius passed to doaggregate() must be a single number, in miles, at least 0, but was not, so
                inferred radius =', radius, 'miles, based on sites2blocks distances found.')
        radius <- radius_inferred(sites2blocks)
      }
    }
    if (radius >= 1.5 * max(sites2blocks$distance, na.rm = TRUE)) {
      warning('radius passed to doaggregate() is at least 1.5x any distance found in sites2blocks,
                suggesting it is larger than the radius that was analyzed by getblocksnearby() --
                changing the reported radius now to be the inferred radius')
      radius <- radius_inferred(sites2blocks)
    }
    if (any(na.omit(sites2blocks$distance) > radius)) {message(paste0(
      "Restricting this analysis to blocks (residents) at distances smaller than radius of ", radius, "\n",
      "as specified in radius parameter passed to doaggregate(), or else inferred from distances reported to doaggregate()\n",
      "even though some larger distances were somehow found in sites2blocks table passed from getblocksnearby() to doaggregate()\n"
    ))}
    if (any(sites2blocks$distance > radius, na.rm = TRUE)) sites2blocks <- sites2blocks[is.na(distance) | distance <= radius, ] # now distance can be NA so let those through here? if handled later
  }
  # end of radius adjustments
  ###################################################### #

  ## validate misc inputs ####

  # ## countcols=NULL, wtdmeancols=NULL,  calctype_maxbg=NULL, calctype_minbg=NULL,    calculatedcols=NULL,# calculatedcols is unused
  #     stopifnot(is.null(countcols)      || (is.vector(countcols)      && is.character(countcols))) #### Too restrictive: all(countcols %in% colnames(blockgroupstats))) # or could require they be in map_headernames$rname
  #     stopifnot(is.null(wtdmeancols)    || (is.vector(wtdmeancols)    && is.character(wtdmeancols)))
  #     stopifnot(is.null(calctype_maxbg) || (is.vector(calctype_maxbg) && is.character(calctype_maxbg)))
  #     stopifnot(is.null(calctype_minbg) || (is.vector(calctype_minbg) && is.character(calctype_minbg)))
  # ## subgroups_type='nh',
  # stopifnot(!is.null(subgroups_type), all(subgroups_type %in%  c('nh' , 'alone' , 'both')))
  # ## include_ejindexes=FALSE, calculate_ratios = TRUE,
  # stopifnot(!is.null(include_ejindexes), is.logical(include_ejindexes), !is.null(calculate_ratios), is.logical(calculate_ratios))
  # ## extra_demog=TRUE, need_proximityscore=FALSE,
  # stopifnot(!is.null(extra_demog), is.logical(extra_demog), !is.null(need_proximityscore), is.logical(need_proximityscore))
  # ## infer_sitepoints=FALSE,
  # stopifnot(!is.null(infer_sitepoints), is.logical(infer_sitepoints))
  # ## called_by_ejamit=FALSE,
  # stopifnot(!is.null(called_by_ejamit), is.logical(called_by_ejamit))
  # ## updateProgress = NULL,
  #  stopifnot(is.null(updateProgress) || (is.function(updateProgress)  && all(c("message_main" , "value") %in% names(formals(updateProgress)))) )
  # ## silentinteractive=TRUE, testing=FALSE,
  # stopifnot(!is.null(silentinteractive), is.logical(silentinteractive), !is.null(testing), is.logical(testing))
  # ## showdrinkingwater = TRUE,
  # stopifnot(!is.null(showdrinkingwater), is.logical(showdrinkingwater))
  # ## showpctowned = TRUE,
  # stopifnot(!is.null(showpctowned), is.logical(showpctowned))
  # ## ...)

  ##################################################### #  ##################################################### #

  # SPECIFY FORMULAS & INDICATORS TO USE ####

  ## *** HARDCODED blockgroup indicator names and formulas, FOR NOW, but..
  #
  # This function could either take as input params these:
  #
  # - lists of variable names and a data.frame (like now),
  #   or
  # - lists of the actual indicator values,
  #   or
  # - it could even be given a table of scores and a table of what to do with each indicator (their names,
  #   formulas for them, etc. LIKE IN map_headernames )
  # for each type of indicator (countcols vs wtdmeancols, etc.),
  ##################################################### #

  ## SUM OF COUNTS, vs WTD AVG, vs via FORMULA (usually ratio of sums of counts)
  # That info is sort of stored already in map_headernames$calculation_type and $denominator
  # see notes in custom_doaggregate(), calc_ejam(), and formulas_ejscreen_acs$formula

  ##################################################### #

  if (include_ejindexes && !exists("bgej")) {
    dataload_dynamic('bgej') # load it on demand when needed
    # if failed to find it, give up
    if (!exists("bgej")) {
      warning("include_ejindexes was set to TRUE but the (very large) bgej file was not found, so EJ Indexes will not be returned")
      include_ejindexes <- FALSE
    } else {
      message('loaded bgej data because include_ejindexes = TRUE')
    }
  }
  if (include_ejindexes) {
    ejnames_raw <- c(names_ej, names_ej_supp, names_ej_state, names_ej_supp_state)
  }

  # But note that names_d_subgroups and related lists should already be defined in built package
  # as either the nh versions or alone versions by the datacreate_names_of_indicators.R script
  # and or in map_headernames metadata
  #
  subs_count = switch(subgroups_type,
                      alone    = names_d_subgroups_alone_count,
                      nh       = names_d_subgroups_nh_count,
                      both     = c(names_d_subgroups_alone_count, names_d_subgroups_nh_count),
                      original = names_d_subgroups_count)
  subs = switch(subgroups_type,
                alone    = names_d_subgroups_alone,
                nh       = names_d_subgroups_nh,
                both     = c(names_d_subgroups_alone, names_d_subgroups_nh),
                original = names_d_subgroups)
  # also see code below that starts with   names_these <-

  if (is.null(countcols)) {

    countcols <- unique(intersect(
      map_headernames$rname[calctype(map_headernames$rname) %in%  "sum of counts"],
      names(blockgroupstats)
    ))
    ## very few of these are not in blockgroupstats, actually:  and it is ok to exclude these from calculation of sums. area_sqmi is handled separately
    # setdiff(map_headernames$rname[calctype(map_headernames$rname) %in%  "sum of counts"], names(blockgroupstats))
    # [1] "nonmins"        "female1849"     "inputAreaMiles" "area_sqmi"

    # countcols <- unique(c(
    #   "pop", # in case it is in names_wts not names_d_other_count
    #   names_d_other_count,
    #   names_d_count,
    #   subs_count
    #
    # ))
    # if  (extra_demog) {
    #   countcols <-  c(countcols, c(
    #
    #     namesbyvarlist('names_d_language_count', 'rname')$rname, #  see also [varin_map_headernames()] [varinfo()] [names_whichlist_multi_key()]
    #     namesbyvarlist('names_d_languageli_count', 'rname')$rname,
    #     "over17", "under18",  "male", "female", "ownedunits", "occupiedunits",
    #     "disab_universe", "disability", "poor"
    #   ))
    # }
  }
  if (is.null(calculatedcols)) {
    # should this be empty and let all be via "wtdmeancols" or "countcols" ? for now.
    #  or  should this include all that could be calculated using formulas  and calc_ejam() ?

    calculatedcols <- unique(c(
      'flagged'   #  "flagged" is not in names(blockgroupstats) so it gets dropped, but currently calculatedcols is not used at all anyway.
    ))
  }

  # DEFAULT COLUMNS TO AGGREGATE VIA POPULATION WEIGHTED AVERAGE OF PARTIAL BLOCKGROUPS IN EACH PLACE
  if (is.null(wtdmeancols)) {
    wtdmeancols <- unique(

      map_headernames$rname[map_headernames$calculation_type == "wtdmean"]

      # # need these now to get ratio to state avg and percentile in state for c('Demog.Index.Supp', 'Demog.Index')
      # c('Demog.Index.Supp.State', 'Demog.Index.State'),
      # names_d,
      # subs,
      # namesbyvarlist('names_d_language', 'rname')$rname, # wtd means but special denominators ! ***
      #  'percapincome',
      # 'lifexyears',
      # names_e

    )
    if (include_ejindexes) {  # will be ignored # they are already there in all cases now
      wtdmeancols <- unique( c(wtdmeancols, ejnames_raw))
    }
  }

  if (is.null(calctype_maxbg)) {
    calctype_maxbg <- map_headernames$rname[calctype(map_headernames$rname) %in%  c("flag", "maxbg")]
    ##   "flag" like yesno_airnonatt = 1 means some part of blockgroup is, so max makes sense if you assume intersected portion can be
    ## approximated as called yes as long as any of bg even outside intersection part, was yes.
  }
  if (is.null(calctype_minbg)) {
    calctype_minbg <- map_headernames$rname[calctype(map_headernames$rname) %in%  c( "minbg")]
    # maybe none? only works for those already in blockgroupstats, not derived scores like distance to nearest site.
  }

  ##################################################### #
  # ..update progress bar in shiny app ####
  if (is.function(updateProgress)) {
    boldtext <- paste0('Calculating indicators at each site and overall')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.2 in non timer approach
  }
  ##################################################### #

  #____________________________________________________   #  ##################################################### #  ######################################################

  # ____AGGREGATE by BLOCK across sites #############################################################################################

  ################################################################ #
  # FIRST, PREPARE TO AGGREGATE BY BLOCK

  ## Use pop weights of nearby blocks ####
  # to track what fraction of each parent blockgroup is considered inside the buffer.
  #    getblocksnearby() already did join that added blockwt column

  # sort rows
  # data.table::setorder(sites2blocks, ejam_uniq_id, bgid, blockid) # might not be needed.. this was done at start, and also will resort in original order at end

  ################################################################ #
  # Just create some new columns in sites2blocks,
  #    by="blockid" here already
  # Using                 DT[, newcolumn := min(xyz), by="blockid"] creates new column in existing DT, with repeat of the same info in each row for duplicate blockids, which is ok. Typically not a large % are duplicated so it is not much slower, and dupes are removed later for overall stats.
  # Using  rolledup_DT <- DT[, summarycol = sum(xyz), by="blockid"] creates a new DT with fewer rows, by summarizing over the 1-2 sites near a given block.

  ## >>>>> VERY VERY SLOW, TO OPTIMIZE ####
  ##  SLOWEST STEP -- THIS TAKES ABOUT HALF THE TOTAL TIME OF ALL doaggregate() ****

  ## _sitecount for each block (ie each resident) ####
  ## _min distance to any site, for each block (each resident's distance from the nearest site) ####

  if (need_proximityscore) {
    ## _Proximity Score of block   ####
    warning( "Note the distance for proximity score might need to get adjusted to be the minimum possible value of 0.9 * effective radius of block_radius_miles which is no longer done by default in getblocksnearby() and 1/d is wrong if distance unadjusted is 0, e.g.")
    sites2blocks[, `:=`(
      proximityscore =  1 / distance,  # score here is for only 1 site per block. summed later across all sites near a given block, then get popwtd mean of block prox scores.
      sitecount = .N,   # how many sites are near this block
      # How far is the closest site, for each unique block (resident, essentially, or actually avg resident in the block)?
      # Must be min(), not distance[1]: sites2blocks is keyed by ejam_uniq_id first, so distance[1] is the distance to the
      # lowest-numbered nearby site, not the nearest one (EJAM#56). data.table GForce makes min() here as fast as distance[1].
      distance_min = min(distance)
    ),
    by = "blockid"]
    if (anyNA(sites2blocks$proximityscore)) {message("Proximity scores were requested but set to Inf where distance=0 as when analyzing unbuffered polygons or FIPS or using unadjusted small distances that can equal zero")}

  } else {

    sites2blocks[, `:=`(
      sitecount = .N,  # how many sites are near this block
      # How far is the closest site, for each unique block (resident, essentially, or actually avg resident in the block)?
      # Must be min(), not distance[1]: sites2blocks is keyed by ejam_uniq_id first, so distance[1] is the distance to the
      # lowest-numbered nearby site, not the nearest one (EJAM#56). data.table GForce makes min() here as fast as distance[1].
      distance_min = min(distance)
    ),
    by = "blockid"]
  }
  ################################################################ #

  ###################################### #
  ## * Unique residents (blocks) only, used for Overall stats ####
  ###################################### #
  # each block only once, and therefore each person only once even if near 2+ sites.
  # For each overall resident (blockid) near 1 or more sites,
  # find and save the info for just the closest single ejam_uniq_id (distance_min)
  # ***    Just for now, the simplistic way to drop duplicate blocks (even if other columns are not duplicates),
  #    which are residents near 2 or more sites, to avoid double-counting them, is unique()
  # This seems fine for overall stats, since you are just dropping a duplicate block
  # so you just need to realize one row with that block had info on site 1 and another row w that duplicated block had info on site 2.
  # So you actually need to sum the counts and proximity scores for the consolidated block,
  # and use the min distance (which block-site had the closer site?)
  # sites2blocks_overall <- unique(sites2blocks, by=blockid)    # would keep all columns but only one nearby site would be kept for each block.
  # Slowest way, but could get all that explicitly maybe like specifying each as max or min

  ##################################################################### #
  # AGGREGATE BY BLOCK (over the 1 or 2 sites it may be near)
  #
  # Using                 DT[, newcolumn := min(xyz), by="blockid"] creates the same info in each row for duplicate blockids, which is ok. Typically not a large % are duplicated so it is not much slower, and dupes are removed later for overall stats.
  # Using  rolledup_DT <- DT[, summarycol = sum(xyz), by="blockid"]  creates a new DT with fewer rows by summarizing over the 1-2 sites near a given block.
  #  So  sites2blocks_overall will have 1 row per block, slightly fewer than above in full sites2blocks.

  if (need_proximityscore) {

    sites2blocks_overall <- sites2blocks[ ,  .(bgid = bgid[1],  # otherwise it has some duplicate rows once siteid dropped, same block twice if it is near 2 sites!
                                               blockwt = blockwt[1],

                                               proximityscore = proximityscore[1], # sum(proximityscore, na.rm = TRUE), # already did sum over all sites near a block.
                                               # distance_avg = stats::weighted.mean(distance, w = blockwt, na.rm = TRUE),
                                               distance_min = distance_min[1],  # already did min or else do only here but not both
                                               sitecount = .N  # typically some blocks are near 2 or more sites in sites2blocks
                                               # sitecount_avg = .N
    ),
    by = "blockid"]

  } else {

    sites2blocks_overall <- sites2blocks[ ,  .(bgid = bgid[1], # otherwise it has some duplicate rows once siteid dropped, same block twice if it is near 2 sites!
                                               blockwt = blockwt[1],

                                               #     proximityscore = proximityscore[1], # sum(proximityscore, na.rm = TRUE), # already did sum over all sites near a block.
                                               # distance_avg = stats::weighted.mean(distance, w = blockwt, na.rm = TRUE),
                                               distance_min = distance_min[1],  # already did min or else do only here but not both
                                               sitecount = .N  # typically some blocks are near 2 or more sites in sites2blocks
                                               # sitecount_avg = .N
    ),
    by = "blockid"]
  }
  # Distance to the closest site counts only blocks where people live (EJAM#56), so the overall and
  # per-blockgroup distance_min skip blocks with no residents. distance_min_avgperson already gives them no weight.
  sites2blocks_overall[!(blockwt > 0), distance_min := NA_real_]
  # At each site, distance_min is the distance to that site, again only for blocks where people live.
  # This column takes the place of distance_min, which sites2blocks no longer needs. That is faster than
  # picking out blocks with residents within each group below, and uses no more memory.
  sites2blocks[, distance_if_residents := data.table::fifelse(blockwt > 0, distance, NA_real_)]
  sites2blocks[, distance_min := NULL]
  #  length(testoutput_getblocksnearby_10pts_1miles$blockid) [1] 11567
  #  length(unique(testoutput_getblocksnearby_10pts_1miles$blockid)) [1] 11334

  #***  ###################################### #
  ## ..update progress bar in shiny app ####
  if (is.function(updateProgress)) {
    boldtext <- paste0('Analyzing blockgroups')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.4 in non timer approach
  }
  #***  ###################################### #
  #____________________________________________________   #  ##################################################### #  ######################################################

  ##################################################### #  ##################################################### #  ##################################################### #

  ##################################################### #


  # ___AGGREGATE by BG, the Distances and Sitecounts___ ######

  ##################################################### #
  ### >>NEED TO CHECK THIS overall calculation here ####
  # - not sure we want these distance/count items here like this:
  # Was going to try to do join of weights and the aggregation by blockid all in this one step? but not tested
  # and may need to do intermed step 1st, where
  # sites2bg <- blockwts[sites2blocks, .(ejam_uniq_id, bgid, distance, bgwt = sum(blockwt, na.rm=TRUE)), on = 'blockid', by =.(ejam_uniq_id, bgid)]
  #
  ## why do sum(blockwt) by bgid  here AGAIN, if already did it above?
  # rm(blockwts) ; gc()  # drop 6m row block table to save RAM # does not seem to be loaded to do that??
  ## ########## #
  #
  ## *** ? ______WHICH OF THESE VERSIONS WAS BETTER? BY REFERENCE should be faster
  #
  # sites2blocks_overall[, bg_fraction_in_buffer_overall := sum(blockwt),     by="bgid"]  # variable not used !
  # sites2blocks[        , bg_fraction_in_buffer_bysite  := sum(blockwt, na.rm = TRUE), by=c("ejam_uniq_id", "bgid")]
  #
  # VERSUS this below..
  ##################################################### #

  # Distances, Proximity scores, and Site counts nearby ####
  #  >>>> *VERY* SLOW, TO OPTIMIZE  - sites2bgs_bysite   <- sites2blocks[   ####
  if (need_proximityscore) {
    warning('proximityscore lacks small distance adjustment factor - not yet implemented') # see notes below

    sites2bgs_bysite   <- sites2blocks[         , {

      if (.GRP %% 50000 == 0 && is.function(updateProgress)) {
        boldtext <- paste0('Analyzing blockgroups')
        updateProgress(message_main = boldtext,
                       value = as.numeric(difftime(Sys.time(), start_time, units = "secs")))
      }
      .(bgwt = sum(blockwt, na.rm = TRUE),     # 550 msec ??

        proximityscore = collapse::fmean(proximityscore,   w = blockwt),
        distance_min   = collapse::fmin(distance_if_residents), # closest block where people live (EJAM#56)
        distance_min_avgperson   = collapse::fmean(distance, w = blockwt), # na.rm = T is default
        sitecount_avg    = collapse::fmean(sitecount, w = blockwt),
        sitecount_max    = collapse::fmax(sitecount ),
        sitecount_unique = collapse::fnunique(ejam_uniq_id)
      )}, by = .(ejam_uniq_id, bgid)]

    #  >>>> SLOW, TO OPTIMIZE - starts with sites2bgs_overall  <- sites2blocks_overall[  ####
    # THIS IS REDUNDANT / inefficient   since we have sites2bg_bysite and bgid already, ?! ***
    # and it will get rolled up by ejam_uniq_id only and by bg only, later

    sites2bgs_overall  <- sites2blocks_overall[ , {

      if (.GRP %% 50000 == 0 && is.function(updateProgress)) {
        boldtext <- paste0('Analyzing blockgroups')
        updateProgress(message_main = boldtext,
                       value = as.numeric(difftime(Sys.time(), start_time, units = "secs")))
      }
      .(bgwt = sum(blockwt, na.rm = TRUE),    # 318 msec

        proximityscore = collapse::fmean(proximityscore,   w = blockwt),
        distance_min = collapse::fmin(distance_min), # already did min or else do only here but not both, or get from _bysite which would be faster?
        distance_min_avgperson = collapse::fmean(distance_min, w = blockwt),
        sitecount_avg  =  collapse::fmean(sitecount,  w = blockwt),
        sitecount_max    = collapse::fmax(sitecount ),
        sitecount_unique = collapse::fmax(sitecount) # this is an underestimate - TO BE FIXED LATER
      )}, by =         "bgid" ]
  } else {
    sites2bgs_bysite   <- sites2blocks[         ,{

      if (.GRP %% 50000 == 0 && is.function(updateProgress)) {
        boldtext <- paste0('Analyzing blockgroups')
        updateProgress(message_main = boldtext,
                       value = as.numeric(difftime(Sys.time(), start_time, units = "secs")))
      }
      .(bgwt = sum(blockwt, na.rm = TRUE),     # 550 msec ??

        # proximityscore = collapse::fmean(proximityscore,   w = blockwt),
        distance_min     = collapse::fmin(distance_if_residents), # closest block where people live (EJAM#56)
        distance_min_avgperson   = collapse::fmean(distance, w = blockwt), # na.rm = T is default
        sitecount_avg    = collapse::fmean(sitecount, w = blockwt),
        sitecount_max    = collapse::fmax(sitecount ),
        sitecount_unique = collapse::fnunique(ejam_uniq_id)
      )}, by = .(ejam_uniq_id, bgid)]

    #  >>>> SLOW, TO OPTIMIZE - starts with sites2bgs_overall  <- sites2blocks_overall[  ####
    # is this redundant since we have sites2bg_bysite and bgid already, and it will get rolled up by ejam_uniq_id only and by bg only, later
    sites2bgs_overall  <- sites2blocks_overall[ , {
      if (.GRP %% 50000 == 0 && is.function(updateProgress)) {
        boldtext <- paste0('Analyzing blockgroups')
        updateProgress(message_main = boldtext,
                       value = as.numeric(difftime(Sys.time(), start_time, units = "secs")))
      }

      .(bgwt = sum(blockwt, na.rm = TRUE),    # 318 msec

        # proximityscore = collapse::fmean(proximityscore,   w = blockwt),
        distance_min = collapse::fmin(distance_min),
        distance_min_avgperson = collapse::fmean(distance_min, w = blockwt),
        sitecount_avg  =  collapse::fmean(sitecount,  w = blockwt),
        sitecount_max    = collapse::fmax(sitecount ),
        sitecount_unique = collapse::fmax(sitecount) # this is an underestimate - TO BE FIXED LATER
      )}, by =         "bgid" ]
  }
  # sites2bgs_overall$sitecount_unique <- sites2bgs_bysite[, --- TO BE FINISHED LATER --- , by="bgid"]

  ###################################### #
  ## _PROXIMITY/ DISTANCE/ SITECOUNT notes   ####
  ###################################### #
  #
  #  Best overall summary numbers:
  # Site counts - avg resident has how many nearby (avg by D group),
  #  and max site count nearby (which wont vary by Demog)
  # Distances - avg resident's distance from site (or distribution by D group)
  #  and distance of closest site (which wont vary by demog).
  #
  ## **NEED TO check/ fix these variable names to be consistent between bysite and overall:
  #
  #         sitecount info to save:
  #
  # sitecount_avg  = how many sites are near the avg person in this bg/site/overall set?
  # sitecount_max  = up to how many sites at most are near anyone in this bg/site/overall set?
  # sitecount_unique  = how many unique sites are near anyone in this bg/site/overall set?
  #   for each bg, keep all (but remember it is how many are near the avg person in this bg)
  #   for each site, keep all (don't need but keep so cols are consistent)
  #   For overall,  keep all (but remember it is how many are near the avg person)

  #       distance stats to save:
  #
  # distance_min  = how close is the closest site to anyone in this bg/site/overall set?f = closest site's distance for any block included in this bg (among all blocks inside buffer)/ at site/ overall.
  # ?distance_avg??  = not really a useful metric? maybe useful to calc avg distance for each demog.
  #   we care about 1 closest, not avg distance to all nearby.
  ##   Distance could be then summarized a couple different ways..
  # distance_min_avgperson ## avg of mins: avg person has a site within x distance = closest site for avg person ;
  #    avg of mins by Demog group: save by bg (or maybe by bg by site) to summarize avg by residential population group, overall and possibly by site.
  # distance_min is for the nearest person # min of mins: at least some people have a site within just x distance = what is the min distance of any site to any person
  ##?? avg of avgs??? what is the avg persons distance from avg site ?? that is not useful , right?

  #        proximityscore stats to save:
  #
  # what is the average persons proximity score for proximity to this set of sites,
  #   for the ones in the radius only?? should we just separately calculate regular proximity scores ignoring distance?
  #    and then report on proximity scores for prox to these sites just like other proximity scores we report here? eg., avg person within 3 miles of any of these sites has proximity score of x.
  # But really site counts and distance of closest are the best overall summary numbers.
  ################################### #

  #____________________________________________________ #  ######################################################

  ##################################################### #
  #  *** JOIN  EJScreen indicators ####
  # joins midsized intermed table of sites and BGs to EJScreen blockgroupstats . . . sites2bgs_overall ??
  ##################################################### #
  #
  # DO JOIN  OF **blockgroupstats**   200 columns, on bgid ,

  # and not sure I can calculate results at same time, since this kind of join is getting a subset of blockgroupstats but grouping by sites2bgs_bysite$ejam_uniq_id  and
  # maybe cannot use blockgroupstats[sites2bgs_bysite,    by=.(ejam_uniq_id)    since ejam_uniq_id is in sites2bgs_bysite not in blockgroupstats table.
  # So, first join blockgroupstats necessary variables to the shorter sites2bgs_bysite:
  ## *** might be efficient to drop the cols we wont need to avoid doing sums aggreg of all subgroups_nh and also subgroups_alone for example if only reporting one of those
  bg_available_cols <- names(blockgroupstats)
  if (include_ejindexes) { # was already set to FALSE if bgej not available
    setDT(bgej)
    bg_available_cols <- c(bg_available_cols, setdiff(intersect(ejnames_raw, names(bgej)), bg_available_cols))
  }
  #   Remember that. . .
  # countcols     # like population count, add up within a buffer
  # wtdmeancols    # we want average person's (or hhld etc.) raw score for percentages and for Environmental (and avg person's PERCENTILE for Summary Indexes )
  # calculatedcols  # use formulas for these (e.g., user-defined custom new indicator)
  countcols_inbgstats      <- intersect(countcols, bg_available_cols)
  wtdmeancols_inbgstats    <- intersect(wtdmeancols, bg_available_cols) # and blockgroupstats at this point includes bgej columns too if include_ejindexes = TRUE
  calculatedcols_inbgstats <- intersect(calculatedcols, bg_available_cols)
  calctype_maxbg           <- intersect(calctype_maxbg, bg_available_cols)
  calctype_minbg           <- intersect(calctype_minbg, bg_available_cols)
  denominator_cols_needed  <- unique(stats::na.omit(calcweight(wtdmeancols_inbgstats)))
  denominator_cols_needed  <- setdiff(denominator_cols_needed, c("", "pop"))
  denominator_cols_inbgstats <- intersect(denominator_cols_needed, bg_available_cols)
  bg_join_cols_bysite <- unique(c(
    "bgid", "ST",
    countcols_inbgstats,
    wtdmeancols_inbgstats,
    denominator_cols_inbgstats,
    calculatedcols_inbgstats,
    calctype_maxbg,
    calctype_minbg
  ))

  ## one small copy: only the blockgroups near these sites, only the columns needed
  bgids_needed <- sites2bgs_overall$bgid
  bg_cols_from_bgstats <- intersect(bg_join_cols_bysite, names(blockgroupstats))
  bgsub <- blockgroupstats[bgid %in% bgids_needed, ..bg_cols_from_bgstats]
  if (include_ejindexes) {
    ej_cols_to_add <- setdiff(bg_join_cols_bysite, bg_cols_from_bgstats)
    bgsub <- bgsub[bgid %in% bgej$bgid[!is.na(bgej$bgid)]] # original merge() was an inner join
    bgsub[bgej, (ej_cols_to_add) := mget(paste0("i.", ej_cols_to_add)), on = "bgid"]
  }
  setcolorder(bgsub, intersect(bg_join_cols_bysite, names(bgsub)))
  sites2bgs_plusblockgroupdata_bysite  <- merge(
    sites2bgs_bysite,  #  but has other cols like   "distance_avg" , "proximityscore"  etc.
    bgsub,
                                                all.x = TRUE, all.y = FALSE, by = 'bgid')

  # just be aware that this is not saving just unique blockgroups, but saves each bgid-ejam_uniq_id pairing???

  bgsub[, ST := NULL] # overall table does not get ST here (results_overall gets ST as NA later)
  sites2bgs_plusblockgroupdata_overall <- merge(
    sites2bgs_overall,
    bgsub,
                                                all.x = TRUE, all.y = FALSE, by = 'bgid')
  rm(bgsub)

  # rm(sites2bgs_overall, sites2bgs_bysite); rm(blockgroupstats)
  ##################################################### #  ##################################################### #

  ######################### #
  ## ..update progress bar in shiny app ####
  if (is.function(updateProgress)) {
    boldtext <- paste0('Joining blockgroups to EJScreen indicators')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
  }
  ######################### #
  #____________________________________________________ #  ######################################################


  # ___AGGREGATE by SITE, the Indicators ___ ####


  ##################################################### #

  # * SUM OF COUNTS for each count indicator at EACH SITE and OVERALL ####

  ##################################################### #

  # weighted sums are used here to assume/approximate the total count is evenly distributed across the blocks in a blockgroup

  ##  Counts Overall (all sites/ whole sector)  ###

  results_overall <- sites2bgs_plusblockgroupdata_overall[ ,  lapply(.SD, function(x) {
    round(sum(x * bgwt, na.rm = TRUE), 1)
  } ), .SDcols = countcols_inbgstats ]

  # to be sum of unique, BY SITE, TO RETURN: blockcount_by_site, bgcount_by_site,

  # others for OVERALL:  count_of_blocks_near_multiple_sites, blockcount_overall, bgcount_overall
  if (is.function(updateProgress)) {
    boldtext <- paste0('Joining blockgroups to EJScreen indicators')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
  }

  ## results_bysite  Counts by site/facility  ###

  results_bysite <- sites2bgs_plusblockgroupdata_bysite[ ,    lapply(.SD, function(x) {
    round(sum(x * bgwt, na.rm = TRUE), 1)

  } ), .SDcols = countcols_inbgstats, by = .(ejam_uniq_id) ]

  if (is.function(updateProgress)) {
    boldtext <- paste0('Joining blockgroups to EJScreen indicators')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
  }
  # results_bysite[1:100,1:8]
  # cbind(sum = prettyNum(results_overall,big.mark = ','))
  # versus if you did not remove duplicate places/people:
  # sites2bgs_plusblockgroupdata_bysite[ ,  .(sums = lapply(.SD, function(x) sum(x * bgwt, na.rm=TRUE))), .SDcols = countcols_inbgstats][1,]
  # 1: 9,978,123
  # but sum(outapi_3mile_100sites$pop[outapi_3mile_100sites$statename != 'PUERTO RICO' ])
  # [1] 10,022,946

  ##################################################### #
  # *  WTD MEAN for some indicators ####
  # ( ENVT, and if include_ejindexes=TRUE, the Summary Indexes too )
  ##################################################### #

  ## started to draft new calc_wtdmeans() etc. here..
  # cbind(table(EJAM::map_headernames$denominator))
  # cbind(table(calcweight(wtdmeancols)))


  ## mean person (or hhld etc.) at each SITE ###
  ## cant really update by reference, adding new columns, bc aggregating at the same time
  #
  # results_bysite_wtdmeans <- calc_wtdmeans(
  #   sites2bgs_plusblockgroupdata_bysite,
  #   score_colnames = wtdmeancols_inbgstat,
  #   wts_denom_colnames = map_headernames$denominator[map_headernames$rname == wtdmeancols_inbgstats],
  #   wts_bg_colname = "bgwt",
  #   by_colname = "ejam_uniq_id"
  # )
  #   ## mean OVERALL ###
  #   ## later, for results_overall, will calc state pctiles once we have them for each site
  #
  #   results_overall_wtdmeans <- sites2bgs_plusblockgroupdata_overall[ ,  lapply(.SD, function(x) {
  #     collapse::fmean(x, w = bgwt * denom) # stats::weighted.mean(x, w = bgwt * pop, na.rm = TRUE)
  #   }), .SDcols = wtdmeancols_inbgstats  ]
  #
  #
  # results_bysite <- merge(results_bysite, results_bysite_wtdmeans, by = "ejam_uniq_id") # dont we need by = "ejam_uniq_id" or just to be clear?  It defaults to merging by the shared key columns between the two tables. If y has no key columns, this defaults to the key of x.
  # results_overall <- cbind(results_overall, results_overall_wtdmeans) # many columns (the wtdmean cols)

  #  >    >>> SLOW, TO OPTIMIZE - WTD.MEAN   ####
  #
  ############################################### #

  #  weights = population count, which for "overall" is bgwt * pop for each bg, and for "bysite" is bgwt * pop per site.

  weights_for_wtdmeancols <- calcweight(wtdmeancols_inbgstats)
  missing_weight_cols <- weights_for_wtdmeancols[!weights_for_wtdmeancols %in% names(sites2bgs_plusblockgroupdata_bysite)]
  missing_weight_cols <- unique(setdiff(missing_weight_cols, "pop"))
  if (length(missing_weight_cols) > 0) {
    legacy_pop_fallback_cols <- "healthinsurance_universe"
    warning_weight_cols <- setdiff(missing_weight_cols, legacy_pop_fallback_cols)
    if (length(warning_weight_cols) > 0) {
      warning("Some weighted-mean denominator columns were not found in blockgroup data, so population weights were used instead: ",
              paste(warning_weight_cols, collapse = ", "))
    }
    weights_for_wtdmeancols[weights_for_wtdmeancols %in% missing_weight_cols] <- "pop"
  }

  popmeancols_inbgstats <- wtdmeancols_inbgstats[weights_for_wtdmeancols == "pop"]

  ##     mean PERSON, AT EACH SITE i.e., by SITE - also could see results_summarized  from batch.summarize()
  results_bysite_popmeans <- sites2bgs_plusblockgroupdata_bysite[ , lapply(.SD, function(x) {
    collapse::fmean(x, w = bgwt * pop)
  }), .SDcols = popmeancols_inbgstats,
  by = .(ejam_uniq_id)]

  results_bysite <- merge(results_bysite, results_bysite_popmeans, by = "ejam_uniq_id")

  ##     mean PERSON OVERALL - also could see results_summarized  from batch.summarize()
  results_overall_popmeans <- sites2bgs_plusblockgroupdata_overall[, lapply(.SD, function(x) {
    collapse::fmean(x, w = bgwt * pop)
  }), .SDcols = popmeancols_inbgstats]

  results_overall <- cbind(results_overall, results_overall_popmeans)

  if (is.function(updateProgress)) {
    boldtext <- paste0('Joining blockgroups to EJScreen indicators')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
  }
  ############################################### #

  #  weights = other types of weights than pop

  weight_types <- setdiff(unique(weights_for_wtdmeancols), "pop")

  for (i in seq_along(weight_types)) {

    #  weights = each type
    this_weight_type_cols <- wtdmeancols_inbgstats[weights_for_wtdmeancols == weight_types[i]]

    ## mean by SITE
    results_bysite_wtdmeans <- sites2bgs_plusblockgroupdata_bysite[, lapply(.SD, function(x) {
      collapse::fmean(x, w = bgwt * get(weight_types[i]))
    }), .SDcols = this_weight_type_cols,
    by = .(ejam_uniq_id)]

    results_bysite <- merge(results_bysite, results_bysite_wtdmeans, by = "ejam_uniq_id")        # merge needed since sorts differ

    ## mean OVERALL
    results_overall_wtdmeans <- sites2bgs_plusblockgroupdata_overall[, lapply(.SD, function(x) {
      collapse::fmean(x, w = bgwt * get(weight_types[i]))
    }), .SDcols = this_weight_type_cols]

    results_overall <- cbind(results_overall, results_overall_wtdmeans) # many columns (the popwtd mean cols)

    if (is.function(updateProgress)) {
      boldtext <- paste0('Joining blockgroups to EJScreen indicators')
      updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
    }
  }
  ############################################### #

  if (!showdrinkingwater) {
    print(results_overall[ , .( drinking)])
    print(results_bysite[ , .(ejam_uniq_id,  drinking)])
    results_overall$drinking <- as.numeric(NA)
    results_bysite$drinking <- as.numeric(NA)
  }
  if (!showpctowned) {
    print(results_overall[ , .(pctownedunits )])
    print(results_bysite[ , .(ejam_uniq_id, pctownedunits)])
    results_overall$pctownedunits <- as.numeric(NA)
    results_bysite$pctownedunits <- as.numeric(NA)
  }
  ############################################### #

  ##     later, for results_overall, will calc state pctiles once we have them for each site

  ##################################################### #
  # * MIN or MAX of blockgroupstats indicators ####
  ##################################################### #

  ##################### #
  # calctype_maxbg  (e.g., the 1/0 code for blockgroups flagged as in area of certain type like nonattain or tribal
  colnames_of_this_calc_type <- calctype_maxbg
  this_function <- collapse::fmax

  # copy of somewhat generic aggregation code:
  #
  if (length(colnames_of_this_calc_type) > 0) {
  results_bysite_this_calc_type <- sites2bgs_plusblockgroupdata_bysite[, lapply(.SD, function(x) {
    this_function(x)
  }), .SDcols = colnames_of_this_calc_type,
  by = .(ejam_uniq_id)]
  results_overall_this_calc_type <- sites2bgs_plusblockgroupdata_overall[, lapply(.SD, function(x) {
    this_function(x)
  }), .SDcols = colnames_of_this_calc_type]
  results_bysite  <- merge(results_bysite, results_bysite_this_calc_type, by = "ejam_uniq_id")
  results_overall <- cbind(results_overall, results_overall_this_calc_type)
  }
  ##################### #
  # calctype_minbg
  colnames_of_this_calc_type <- calctype_minbg
  this_function <- collapse::fmin

  # copy of somewhat generic aggregation code:
  #
  if (length(colnames_of_this_calc_type) > 0) {
  results_bysite_this_calc_type <- sites2bgs_plusblockgroupdata_bysite[, lapply(.SD, function(x) {
    this_function(x)
  }), .SDcols = colnames_of_this_calc_type,
  by = .(ejam_uniq_id)]
  results_overall_this_calc_type <- sites2bgs_plusblockgroupdata_overall[, lapply(.SD, function(x) {
    this_function(x)
  }), .SDcols = colnames_of_this_calc_type]
  results_bysite  <- merge(results_bysite, results_bysite_this_calc_type, by = "ejam_uniq_id")
  results_overall <- cbind(results_overall, results_overall_this_calc_type)
  }
  ##################################################### #
  # * MIN or MAX distance or sitecount ####
  ##################################################### #

  # this is actually not used currently:
  # calculatedcols <- c(calculatedcols_inbgstats,
  #                     "distance_min" ,
  #                     "sitecount_max")

  # sitecount_avg  = how many sites are near the avg person in this bg/site/overall set?
  # sitecount_max  = up to how many sites at most are near anyone in this bg/site/overall set?
  # sitecount_unique  = how many unique sites are near anyone in this bg/site/overall set?
  #
  # distance_min  = how close is the closest site to anyone in this bg/site/overall set?f = closest site's distance
  # distance_min_avgperson ## avg of mins: avg person has a site within x distance = closest site for avg person ;

  #XXX sites2bgs_plusblockgroupdata_bysite actually has each bgid despite the variable name
  # print(names(sites2bgs_plusblockgroupdata_bysite))
  # "proximityscore"
  # [5] "distance_min"  "distance_min_avgperson"
  # [7] "sitecount_avg"  "sitecount_max"  "sitecount_unique"

  # Averages are weighted by bgwt * pop, the residents of each blockgroup who are inside the buffer,
  # as for every other average in doaggregate(). Weighting by pop alone (the whole blockgroup) gave
  # blockgroups barely inside the buffer, at its far edge, as much weight as those fully inside (EJAM#56).
  results_bysite_minmax <- sites2bgs_plusblockgroupdata_bysite[ , .(
    distance_min = collapse::fmin(distance_min),
    distance_min_avgperson = collapse::fmean(distance_min_avgperson, w = bgwt * pop),
    sitecount_max    = collapse::fmax(sitecount_max ) ,

    sitecount_unique = 1L, # this site itself; sites that share residents with others are updated just below
    sitecount_avg    = collapse::fmean(sitecount_avg, w = bgwt * pop)

  ), by = .(ejam_uniq_id) ]

  ## _sitecount_unique at each site ####
  # How many unique sites (this one included) are near anyone who is near this site?
  # 1 means no overlap with any other site; 3 means some residents near this site are also near 2 other sites (EJAM#56).
  # sitecount_overlapping is the same count without this site: how many OTHER analyzed sites share residents with it.
  # Two sites overlap if they share a block that has residents (blockwt > 0), so only blocks near 2+ sites matter.
  # A shared block with no residents does not count, so a site can have sitecount_max 2 but sitecount_unique 1.
  # A compact FIPS table (one row per blockgroup, from getblocksnearby_from_fips(compact = TRUE)) uses the
  # blockgroup's lowest block ID in every row for that blockgroup, so 2 FIPS units sharing a blockgroup share that blockid.
  # A table mixing compact rows and block rows (EJAM#778) would need to compare compact rows by bgid instead.
  sites2blocks_shared <- sites2blocks[sitecount > 1L & !is.na(blockid) & blockwt > 0, .(ejam_uniq_id, blockid)]
  if (NROW(sites2blocks_shared) > 0) {
    # The self-join below makes one row per pair of sites at each shared block, which is sum(sitecount) over these rows.
    if (sites2blocks[sitecount > 1L & !is.na(blockid) & blockwt > 0, sum(as.numeric(sitecount))] <= 2e7) {
      # Typical analyses: list each pair of sites sharing a block, then count unique pairs. Takes < 0.1 s.
      site_pairs <- sites2blocks_shared[sites2blocks_shared, on = "blockid",
                                        .(ejam_uniq_id = x.ejam_uniq_id, other_id = i.ejam_uniq_id),
                                        allow.cartesian = TRUE, nomatch = NULL]
      sitecount_unique_bysite <- unique(site_pairs)[, .(sitecount_unique = .N), by = "ejam_uniq_id"]
      rm(site_pairs)
    } else {
      # Many sites sharing many blocks (e.g., 500 sites at 3 miles in one city): the pairs list would need 100M+ rows.
      # Instead, a sparse site-by-block matrix times its transpose is nonzero where 2 sites share any of these blocks.
      site_grp  <- collapse::GRP(sites2blocks_shared$ejam_uniq_id)
      block_grp <- collapse::GRP(sites2blocks_shared$blockid)
      site_by_block <- Matrix::sparseMatrix(i = site_grp$group.id, j = block_grp$group.id, x = 1,
                                            dims = c(site_grp$N.groups, block_grp$N.groups))
      site_by_site <- Matrix::tcrossprod(site_by_block)
      sitecount_unique_bysite <- data.table(ejam_uniq_id = site_grp$groups[[1]],
                                            sitecount_unique = as.integer(Matrix::colSums(site_by_site != 0)))
      rm(site_grp, block_grp, site_by_block, site_by_site)
    }
    results_bysite_minmax[sitecount_unique_bysite, sitecount_unique := i.sitecount_unique, on = "ejam_uniq_id"]
    rm(sitecount_unique_bysite)
  }
  rm(sites2blocks_shared)
  results_bysite_minmax[, sitecount_overlapping := sitecount_unique - 1L]
  data.table::setcolorder(results_bysite_minmax, "sitecount_overlapping", after = "sitecount_unique")
  #
  results_bysite <- merge(results_bysite, results_bysite_minmax, by = "ejam_uniq_id") # data.table uses by=, not on=, for merge() or groupingby, and uses on=  for JOINS!
  if (is.function(updateProgress)) {
    boldtext <- paste0('Joining blockgroups to EJScreen indicators')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
  }
  # Overall stats use the _overall table, which counts each resident once and gives each one the
  # distance to the NEAREST site. The _bysite table counts a resident near 2 sites twice, once
  # at each site's distance, which overstated the avg person's distance to the closest site (EJAM#56).
  results_overall_minmax <- sites2bgs_plusblockgroupdata_overall[ , .(
    distance_min = collapse::fmin(distance_min),
    distance_min_avgperson = collapse::fmean(distance_min_avgperson, w = bgwt * pop),
    sitecount_max    = collapse::fmax(sitecount_max ) ,

    sitecount_unique = collapse::fnunique(sites2bgs_plusblockgroupdata_bysite$ejam_uniq_id), # sites with any blocks nearby, even blocks with no residents
    sitecount_overlapping = sum(results_bysite_minmax$sitecount_overlapping > 0L), # sites that share residents with any other site
    sitecount_avg     = collapse::fmean(sitecount_avg, w = bgwt * pop)
  ) ]
  results_overall <- cbind(results_overall, results_overall_minmax) # cbind not merge, since only 1 row

  if (is.function(updateProgress)) {
    boldtext <- paste0('Joining blockgroups to EJScreen indicators')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #value was 0.6 in non timer approach
  }
  # note that max E or D score of any bg near a given site must be calculated later,
  # outside of doaggregate(), using results_bybg_people table
  # not here, since it needs the calculated E or D scores done below.

  ##################################################### #  ##################################################### #

  # * COUNT BLOCKS OR BGS  ####
  #
  # Is that at all useful really?? also, the zero-block zero-population blocks are not in the sites2blocks table, so this is not reporting on those with 0 blocks nearby.
  # "blockcount_near_site"            "bgcount_near_site"
  # A compact sites2blocks table, as from getblocksnearby_from_fips(compact = TRUE), has one row per blockgroup
  # standing for all its blocks, with the number of blocks in column blockcount.
  has_blockcount <- "blockcount" %in% names(sites2blocks)
  if (has_blockcount) {
    blockcount_by_site <- sites2blocks[, .(blockcount_near_site = sum(data.table::fifelse(is.na(blockid), 0L, data.table::fcoalesce(as.integer(blockcount), 1L)))), by = ejam_uniq_id]
  } else {
    blockcount_by_site <- sites2blocks[, .(blockcount_near_site = sum(!is.na(blockid))),  by = ejam_uniq_id]
  }
  bgcount_by_site    <- sites2blocks[, .(bgcount_near_site = collapse::fnunique(bgid[!is.na(bgid)])), by = ejam_uniq_id]

  results_bysite <- merge(results_bysite, blockcount_by_site, by = "ejam_uniq_id")
  results_bysite <- merge(results_bysite, bgcount_by_site,    by = "ejam_uniq_id")

  sites2bgs_plusblockgroupdata_bysite[, c("bgcount_near_site", "blockcount_near_site") := NA]
  ##################################################### #

  # ____OVERALL ###

  ##################################################### #  ##################################################### #
  # * COUNT SITES NEARBY ####
  # * overall, HOW OFTEN ARE BLOCKS,BGS NEAR >1 SITE?  ###
  # Note this is NOT like the other metrics - this is just an overall stat to report once over the whole set of sites and bgs.
  if (has_blockcount) {
    # each row stands for blockcount blocks (1 if NA)
    block_rows_n <- sites2blocks[!is.na(blockid), .(blockid, blockcount = data.table::fcoalesce(as.integer(blockcount), 1L))]
    blockcount_overall <- block_rows_n[, .(blockcount = blockcount[1]), by = blockid][, sum(blockcount)]
    count_of_blocks_near_multiple_sites <- block_rows_n[, sum(blockcount)] - blockcount_overall
    rm(block_rows_n)
  } else {
  count_of_blocks_near_multiple_sites <- sites2blocks[, length(collapse::na_rm(blockid))] - sites2blocks_overall[, length(collapse::na_rm(blockid))]  # sum(!is.na(sites2blocks$blockid)) - sum(!is.na(sites2blocks_overall$blockid)) # removes NA rows to get right counts
  blockcount_overall     <-  sites2blocks[, collapse::fnunique(collapse::na_rm(blockid))] # blockid[!is.na(blockid)])]
  }
  bgcount_overall        <-  sites2blocks[, collapse::fnunique(collapse::na_rm(bgid))]    # bgid[!is.na(bgid)])]
  # how many blockgroups here were found near 1, 2, or 3 sites?
  # e.g., 6k bg were near only 1/100 sites tested, 619 near 2, 76 bg had 3 of the 100 sites nearby.
  # table(table(sites2bgs_bysite$bgid))

  results_overall <- cbind(results_overall, blockcount_near_site = blockcount_overall) # 1 new col and then changed name to match it in results_bysite ---------------------------------------------- -
  results_overall <- cbind(results_overall, bgcount_near_site = bgcount_overall)       # 1 new col and then changed name to match it in results_bysite ---------------------------------------------- -
  ##################################################### #  ##################################################### #

  ##################################################### #
  ## ..update progress bar in shiny app ####
  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  ##################################################### #

  #################### #
  ## We mainly report AVERAGE D and E indicator score near each site, but
  ##   we could save the "worst-case blockgroup" i.e., the MAX of each %D or E indicator score out of all the blockgroups near each Site.
  ##  Comparing sites that way
  ##  (e.g., which site has poorest single blockgroup? i.e., what is worst site as measured by highest nearby blockgroup-level %poor?)
  ##    need to calculate that MAX from raw bg data when you aggregate by ejam_uniq_id, doing MAX not just AVG or SUM.
  ## something like this?
  #
  # results_bysite_minmax_ED <- sites2bgs_plusblockgroupdata_bysite[, lapply(
  #   .SD, max(x, na.rm = TRUE)),
  #   .SDcols = c(names_e, names_d, names_d_subgroups),
  #    by = .(ejam_uniq_id)]
  #
  #################### #
  #____________________________________________________  #  ##################################################### #  ######################################################

  ##################################################### #  ##################################################### #
  #
  ## WHAT STATE IS EACH SITE IN? ####
  #
  # Need the US State each site is (mostly) in, to be able to report indicator scores as state percentiles.
  # Assign each site a ST, statename, REGION, in_how_many_states
  # using the sites2states table created earlier.
  # After aggregating blocks to BGs, convert raw BG scores to state.pctiles, via statestats lookup.
  #  [OR, if fast/efficient, maybe every BG in blockgroupstats should already have its own state pctile scores columns, in which case wont need to look up those bg pctiles via raw scores!]
  #
  # * and an extra feature could be-- using BG-scale dataset (per site or at least overall) calc avg state pctile in each Demog group (per site or at least overall).
  #   (but probably dont want to just do bg-wtd-popwtd avg of those bg-specific pctiles to get overall pctiles per site??);
  # and then do rollup of raw scores from bgs to just sites,
  #  and using state of each site, [ignore blockgroups near site that are in a different state than the site's central point, right?]
  # *** aggregated raw scores at each site can be looked up and reported as percentile in that state;
  # *** popwtd avg of sites state pctiles (not raw scores) will be used as the overall state pctiles.
  #  (Because each site has a different site, you cannot just convert overall raw scores to state pctiles).
  #  ##################################################### #
  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  #  ##################################################### #

  if (is.character(results_bysite$ejam_uniq_id)) { # xxx
    sites2states$ejam_uniq_id <- as.character(sites2states$ejam_uniq_id)
  }
  if (is.character(sites2states$ejam_uniq_id)) {
    results_bysite$ejam_uniq_id <- as.character(results_bysite$ejam_uniq_id)
  }
  results_bysite[sites2states, ST := ST, on = "ejam_uniq_id"] # check this, including when ST is NA ***
  suppressWarnings({
  results_bysite[ , statename := fips2statename(fips_state_from_state_abbrev(ST))]
  results_bysite[ , REGION := fips_st2eparegion(fips_state_from_state_abbrev(ST))]
  results_bysite[sites2states, in_how_many_states := in_how_many_states, on = "ejam_uniq_id"]
  })
  results_overall$ST <- NA
  results_overall$statename <- NA
  results_overall$REGION <- NA
  results_overall$ejam_uniq_id <- NA  ## adds blank ejam_uniq_id column to results_overall (no longer tied to include_ejindexes)
  results_overall$in_how_many_states <- length(unique(na.omit(results_bysite$ST)))

  # results_bybg_people$ST is created from sites2bgs_plusblockgroupdata_bysite$ST and ST is already in that table
  # since ST was joined from blockgroupstats around line 569, for each bg, but that is not always 1 state for a given site.
  # sites2bgs_plusblockgroupdata_bysite[, statename := stateinfo$statename[match(ST, stateinfo$ST)]]  # same as the very slightly slower.. fips2statename(fips_state_from_state_abbrev(ST))
  suppressWarnings({
  sites2bgs_plusblockgroupdata_bysite[, statename := fips2statename(fips_state_from_state_abbrev(ST))]
  sites2bgs_plusblockgroupdata_bysite[, REGION := fips_st2eparegion(fips_state_from_state_abbrev(ST))]
  sites2bgs_plusblockgroupdata_bysite[, in_how_many_states := 1] # since a single blockgroup can only be in one state
  })
  #  ##################################################### #  ##################################################### #
  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  ##################################################### #
  ### PERCENTILES - express raw scores (from results_bysite AND  results_overall) in percentile terms ####
  #  VIA  lookup tables of US/State  percentiles, called usastats   and statestats
  #
  #  *** this should be extracted as a function (but keeping the efficiency of data.table changes by reference using := or set___)
  # these lines about names of variables should be pulled out of here and defined as params or another way
  # to specify which variables get converted to percentile form ***
  # CONSIDER USING HERE HELPER FUNCTION  calc_pctile_columns()    ***
  ##################################################### #

  # the ejscreen community report shows percentiles only for E,D,EJ, plus health,climate,criticalservice tables:
  subs_drop = switch(subgroups_type,
                     alone    = "names_d_subgroups_nh",
                     nh       = "names_d_subgroups_alone",
                     both     = NULL,
                     original = "names_d_subgroups_alone")

  subs_list <- switch(subgroups_type,
                      nh = "names_d_subgroups_nh",
                      alone = "names_d_subgroups_alone",
                      both = c("names_d_subgroups_alone", "names_d_subgroups_nh"),
                      original = "names_d_subgroups")

  namelists <- c(
    'names_e', 'names_d', subs_list,
    'names_health', 'names_climate', 'names_criticalservice',
    'names_age', 'names_community', 'names_d_extra',
    'names_d_language', 'names_d_languageli'
  )
  varsneedpctiles <- map_headernames %>%
    ## need to pull rows in same order of name lists
    slice(unlist(sapply(namelists, function(a) which(map_headernames$varlist %in% a)))) %>%
    filter(!(.data$rname %in% c("Demog.Index.State", "Demog.Index.Supp.State"))) %>%
    filter(!(.data$calculation_type %in% c("flag", "sum of counts"))) %>%
    distinct(rname) %>% pull(rname)
  if (is.null(subs_drop)) {
  } else {
    subs_drop <- namesbyvarlist(subs_drop)$rname
    subs_drop <- setdiff(subs_drop, 'pcthisp')
  }
  varsneedpctiles <- intersect(varsneedpctiles, names(results_bysite))
  varsneedpctiles <- setdiff(varsneedpctiles, subs_drop)
  varsneedpctiles <- intersect(intersect(varsneedpctiles, names(usastats)), names(statestats)) # omits the EJ indexes since name state.EJ... in the statestats. Does not omit Demog Indexes but those are done later.
  varnames.us.pctile    <- paste0(      'pctile.', varsneedpctiles) # but EJ Indexes do not follow that naming scheme and are handled with separate code
  varnames.state.pctile <- paste0('state.pctile.', varsneedpctiles) # but EJ Indexes do not follow that naming scheme and are handled with separate code
  # note EJ Indexes and Demog Indexes percentiles are special cases and done separately below.
  #Recoded version of the loops in the original doaggregate to make it more efficient.
  #Use data.table instead of data.frame for in place updates instead of creating and binding new data frames
  #Use vectorized operations instead of for loops
  #Processes entire columns at once for reduced overhead

  setDT(results_bysite)
  setDT(results_overall)

  results_bysite[, (varnames.us.pctile) := NA_real_]
  results_overall[, (varnames.us.pctile) := NA_real_]
  results_bysite[, (varnames.state.pctile) := NA_real_]

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  columns_bysite <- results_bysite[, .SD, .SDcols = varsneedpctiles]
  columns_overall <- results_overall[, .SD, .SDcols = varsneedpctiles]

  # drop the mean and std rows once here, instead of pctile_from_raw_lookup() copying the whole lookup table on every call
  usastats_pctiles   <- usastats[!(usastats$PCTILE %in% c("mean", "std")), ]
  statestats_pctiles <- statestats[!(statestats$PCTILE %in% c("mean", "std")), ]
  valid_us_vars <- varsneedpctiles[varsneedpctiles %in% colnames(usastats)]
  valid_us_pctl_names <- varnames.us.pctile[varsneedpctiles %in% colnames(usastats)]

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }

  if (length(valid_us_vars) > 0) {
    results_bysite[, (valid_us_pctl_names) := lapply(valid_us_vars, function(var) {
      # but note newer vectorized calc_pctile_columns() ***
      pctile_from_raw_lookup(
        columns_bysite[[var]],
        varname.in.lookup.table = var,
        lookup = usastats_pctiles
      )
    })]
  }

  valid_us_vars_overall <- valid_us_vars[valid_us_vars %in% colnames(results_overall)]
  valid_us_pctl_names_overall <- valid_us_pctl_names[valid_us_vars %in% colnames(results_overall)]

  if (length(valid_us_vars_overall) > 0) {
    results_overall[, (valid_us_pctl_names_overall) := lapply(valid_us_vars_overall, function(var) {
      # but note newer vectorized calc_pctile_columns()
      pctile_from_raw_lookup(
        columns_overall[[var]],
        varname.in.lookup.table = var,
        lookup = usastats_pctiles
      )
    })]
  }

  vars_not_in_overall <- setdiff(valid_us_pctl_names, valid_us_pctl_names_overall)
  if (length(vars_not_in_overall) > 0) {
    results_overall[, (vars_not_in_overall) := NA_real_]
  }

  ######################################## #    ######################################## #
##### SECTION BELOW APPROX COULD BE REPLACED BY the vectorized calc_pctile_columns(results_bysite) *** ########## #

  myvars_to_use <- ifelse(varsneedpctiles %in% c("Demog.Index", "Demog.Index.Supp"),
                          paste0(varsneedpctiles, ".State"), varsneedpctiles)

  valid_state_vars <- varsneedpctiles[varsneedpctiles %in% colnames(statestats) & myvars_to_use %in% colnames(results_bysite)]
  valid_state_pctl_names <- varnames.state.pctile[varsneedpctiles %in% colnames(statestats) & myvars_to_use %in% colnames(results_bysite)]
  valid_state_vars_to_use <- myvars_to_use[varsneedpctiles %in% colnames(statestats) & myvars_to_use %in% colnames(results_bysite)]
               # "Demog.Index",                  "Demog.Index.Supp"       are in valid_state_vars
  # "state.pctile.Demog.Index"      "state.pctile.Demog.Index.Supp"       are in valid_state_pctl_names
               # "Demog.Index.State"             "Demog.Index.Supp.State" are in valid_state_vars_to_use

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  if (length(valid_state_vars) > 0) {

    ######################################## #
    # This now loops over the indicators (via mapply), because
    #
    #   pctile_from_raw_lookup() can handle only these options for inputs:
    #
    #   A. a vector of scores and vector of corresponding zones (States),
    #     for only 1 indicator (e.g., pctlowinc)
    #     i.e., call it inside a loop over say 32 indicators.
    #
    #   B. a vector of scores and vector of corresponding indicator names,
    #     in only 1 zone (e.g. 1 State).
    #     You would need to use it within a loop over 1 to 50+ "states"
    ######################################## #

    columns_bysite_state <- as.list(results_bysite[, ..myvars_to_use])
    st_vector <- results_bysite$ST
    idx_not_na_st <- !is.na(st_vector)

    results_bysite[!idx_not_na_st, (valid_state_pctl_names) := NA_real_]

    results_bysite[idx_not_na_st, (valid_state_pctl_names) := mapply(function(var, var_to_use) {

      pctile_from_raw_lookup(
        columns_bysite_state[[var_to_use]][idx_not_na_st],
        varname.in.lookup.table = var,
        lookup = statestats_pctiles,
        zone = ST # ST is already limited to non_na values via data.table filter above
      )
    }, valid_state_vars, valid_state_vars_to_use, SIMPLIFY = FALSE)]
    ######################################## #
  }
  ######################################## #    ######################################## #

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  ### Summary INDEX PERCENTILES####

  if (include_ejindexes) {

    varnames.us.pctile_EJ <- c(names_ej_pctile, names_ej_supp_pctile)
    varnames.state.pctile_EJ <- c(names_ej_state_pctile, names_ej_supp_state_pctile)
    ejnames_pctile <- c(varnames.us.pctile_EJ, varnames.state.pctile_EJ)

    results_bysite[, (varnames.us.pctile_EJ) := NA_real_]
    results_bysite[, (varnames.state.pctile_EJ) := NA_real_]
    results_overall[, (varnames.us.pctile_EJ) := NA_real_]

    valid_ej_vars_us <- ejnames_raw[ejnames_raw %in% names(usastats) & ejnames_raw %in% colnames(results_bysite)]
    valid_ej_vars_state <- ejnames_raw[ejnames_raw %in% names(statestats) & ejnames_raw %in% colnames(results_bysite)]

    columns_bysite_ej <- as.list(results_bysite[, ..ejnames_raw])
    columns_overall_ej <- as.list(results_overall[, ..ejnames_raw])
    if (length(valid_ej_vars_us) > 0) {
      results_bysite[, (varnames.us.pctile_EJ) := lapply(valid_ej_vars_us, function(var) { # could replace with vectorized calc_pctile_columns()
        pctile_from_raw_lookup(
          columns_bysite_ej[[var]],
          varname.in.lookup.table = var,
          lookup = usastats_pctiles
        )
      })]
    }

    if (is.function(updateProgress)) {
      boldtext <- paste0('Computing results')
      updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
    }

    if (length(valid_ej_vars_us) > 0) {
      results_overall[, (varnames.us.pctile_EJ) := lapply(valid_ej_vars_us, function(var) { # could replace with vectorized calc_pctile_columns()
        pctile_from_raw_lookup(
          columns_overall_ej[[var]],
          varname.in.lookup.table = var,
          lookup = usastats_pctiles
        )
      })]
    }

    if (length(valid_ej_vars_state) > 0) {
      st_vector <- results_bysite$ST
      idx_not_na_st <- !is.na(st_vector)

      results_bysite[idx_not_na_st, (varnames.state.pctile_EJ) := lapply(valid_ej_vars_state, function(var) { # could replace with vectorized calc_pctile_columns()
        pctile_from_raw_lookup(
          columns_bysite_ej[[var]][idx_not_na_st],
          varname.in.lookup.table = var,
          lookup = statestats_pctiles,
          zone = ST[idx_not_na_st]
        )
      })]
      results_bysite[!idx_not_na_st, (varnames.state.pctile_EJ) := NA_real_]
    }
    varnames.state.pctile <- c(varnames.state.pctile, varnames.state.pctile_EJ)
  }

  ############################################################################## #
  #
  ### *** OVERALL AVG of STATE PERCENTILES ####
  #  (as popwtd mean of sites state pctiles - which seems bizarre but not sure how else you would do it)
  # The overall state percentile is either simply the pop wtd mean of state percentiles of each site’s average person’s suppl demog index across all the sites,
  # or, other idea:
  #   maybe is the percentile of the raw average compared to adjusted national percentiles table,
  # where that table is adjusted based on what they would be if those states had the pop counts seen at the sites analyzed, which is more complicated
  # – essentially construct a nation that has the same state populations as the nearby populations analyzed? something like that.
  #
  # now that site-specific percentiles have been calculated and looked up,
  # you can calculate that overall state percentiles from those as a pop wtd mean (not by looking them up from raw scores as would be done for US pctiles, since each site may be in its own state)
  #
  # We will not bother using a specific denominator for each indicator - population weighted should make sense here.

  state.pctile.cols_overall <-  results_bysite[ ,  lapply(.SD, function(x) {
    collapse::fmean(x, w = pop)  # stats::weighted.mean(x, w = pop, na.rm = TRUE)
  }), .SDcols = varnames.state.pctile ]
  results_overall <- cbind(results_overall, state.pctile.cols_overall)
  #____________________________________________________  #  ##################################################### #  ######################################################

  ############################################################################## #
  #
  # US and STATE AVERAGES ####
  #     FOR EACH INDICATOR (repeated for all site rows) ###

  # THESE CALCULATIONS AND OUTPUTS WILL BE LIMITED HERE TO THE INDICATORS THAT ARE ACTUALLY FOUND IN THE OUTPUTS SO FAR
  #  i.e. found in   results_bysite
  #   AND in LOOKUP TABLES (statestats, usastats)
  # To be extra careful here, restrict it to only the ones found in all 3 places:
  #  us and state percentile lookup tables, and in results_bysite
  perfectnames <- function(x) intersect(intersect(intersect(x, names(usastats)), names(statestats)), names(results_bysite))

  ### (dont need avg of raw Summary Indexes
  ## (we dont want to show a ratio to avg for raw Summary Indexes, and no other reason to find those averages, since those raw scores are harder to interpret than Residential Pop. or Envt raw scores)

  ######################################### #
  # **** names_these and related lists are defined by EJAM already,
  # but want to ensure it uses the right version(s) of subgroups !

  names_these <- c(names_d, subs, names_e) # to use nh or alone or both!!
  ### varsneedpctiles  now has more indicators than just d,subs,e,
  ### so we need to get averages etc. for all of those now for community report
  names_these <- unique(c(names_these, varsneedpctiles))
  names_these <- perfectnames(names_these)
  # THESE ARE ALREADY IN EJAM package but this ensures they are also in usastats, statestats, and results_bysite
  names_these_avg               <- paste0(      "avg.", names_these) # allows for "both" nh and alone, and also doing it this way limits it to the subset found by perfectnames(names_these)
  names_these_state_avg         <- paste0("state.avg.", names_these) # c(names_d_state_avg,    names_d_subgroups_state_avg,    names_e_state_avg)  #
  names_these_ratio_to_avg       <- paste0("ratio.to.", names_these_avg )   # <- c(names_d_ratio_to_avg, names_d_subgroups_ratio_to_avg, names_e_ratio_to_avg) #
  names_these_ratio_to_state_avg <- paste0("ratio.to.", names_these_state_avg) #  <- c(names_d_ratio_to_state_avg, names_d_subgroups_ratio_to_state_avg, names_e_ratio_to_state_avg)  #
  ######################################### #
  ### Statewide  ####

  # CONSIDER USING HERE HELPER FUNCTION  calc_avg_columns()    ***

  # pull averages from statestats table (note using data.frame syntax here not data.table)
  # There may be a cleaner way to do this part ***
  stinfo <- data.table::setDT(statestats[ statestats$PCTILE == "mean" , c("REGION", names_these)])
  data.table::setnames(stinfo, "REGION", "ST")
  state.avg.cols_bysite <- stinfo[results_bysite[,.(ST)],  on = "ST"]
  # rename the colnames to be state.avg. instead of just basic names
  data.table::setnames(state.avg.cols_bysite,  names_these, names_these_state_avg )
  state.avg.cols_bysite[, ST := NULL]

  results_bysite <- cbind(results_bysite, state.avg.cols_bysite)  # cbind?? collapse:: has a faster way   ************

  #### >>> calc Overall avg person at group of sites as a whole, as popwtd mean of all the various states' averages !!   ####
  # This is not something EJScreen ever had to do for a single site because it is (entirely or at least mostly) in a single state.
  # using pop as weights is ok for this even though technically you
  # might want to use a different denominator (weight) for some indicators as is done when aggregating all blockgroups at one site.
  state.avg.cols_overall <-  results_bysite[ ,  lapply(.SD, function(x) {
    collapse::fmean(x, w = pop)   # stats::weighted.mean(x, w = pop, na.rm = TRUE)
  }), .SDcols = names_these_state_avg] # fixed now?

  results_overall <- cbind(results_overall, state.avg.cols_overall)

  ############################################################################## #
  ### Nationwide  ####

  avg.cols_overall <-   usastats[ usastats$PCTILE == "mean",  names_these] # not a data.table, or it would need to say  usastats[ PCTILE == "mean",  ..names_these]
  ## all.equal( as.vector(unlist(avg.cols_overall)), as.vector(unlist( data.frame(t( usastats_means(names_these, dig = 7)  ))  ) ) ) # TRUE, but that function is not any simpler for getting the means
  # rename the colnames to avg instead of just basic name
  data.table::setnames(avg.cols_overall,  names_these,  names_these_avg)

  results_overall <- cbind(results_overall, avg.cols_overall)
  results_bysite <- cbind(results_bysite,   avg.cols_overall) # collapse:: has a faster way   ? want that single row data.table repeated once per site here

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  ############################################################################## #

  if (calculate_ratios) {
    # RATIO to AVERAGE  ####
    #
    ## RATIOS TO US AVG ###
    ratios_to_avg_bysite  <-
      results_bysite[, ..names_these] /
      results_bysite[, ..names_these_avg]

    ratios_to_avg_overall <-
      results_overall[, ..names_these] /          # AVERAGE PERSON score OVERALL, RIGHT?
      results_overall[, ..names_these_avg]

    ## RATIOS TO STATE AVG ###
    ratios_to_state_avg_bysite  <-
      results_bysite[, ..names_these] /
      results_bysite[, ..names_these_state_avg]

    ratios_to_state_avg_overall <-
      results_overall[, ..names_these] /
      results_overall[, ..names_these_state_avg]

    # add those all to results tables
    colnames(ratios_to_avg_bysite)  <- names_these_ratio_to_avg
    colnames(ratios_to_avg_overall) <- names_these_ratio_to_avg
    colnames(ratios_to_state_avg_bysite)  <- names_these_ratio_to_state_avg
    colnames(ratios_to_state_avg_overall) <- names_these_ratio_to_state_avg

    ############################### #
    ###>>>Demog.Index SPECIAL CASE ####

    ratios_to_state_avg_bysite$ratio.to.state.avg.Demog.Index.Supp <-
      results_bysite$Demog.Index.Supp.State /
      results_bysite$state.avg.Demog.Index.Supp

    ratios_to_state_avg_overall$ratio.to.state.avg.Demog.Index.Supp <-
      results_overall$Demog.Index.Supp.State /
      results_overall$state.avg.Demog.Index.Supp

    ratios_to_state_avg_bysite$ratio.to.state.avg.Demog.Index <-
      results_bysite$Demog.Index.State /
      results_bysite$state.avg.Demog.Index

    ratios_to_state_avg_overall$ratio.to.state.avg.Demog.Index <-
      results_overall$Demog.Index.State /
      results_overall$state.avg.Demog.Index
    results_bysite  <- cbind(results_bysite,  ratios_to_avg_bysite,  ratios_to_state_avg_bysite)   # collapse:: has a faster way than cbind here!
    results_overall <- cbind(results_overall, ratios_to_avg_overall, ratios_to_state_avg_overall)
  }

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  # ________________________________________________________________________############ #  ########################

  #***  ###################################### #
  # RADIUS (inferred or passed here) added to results  ####

  results_overall[ , radius.miles := radius]
  results_bysite[  , radius.miles := radius]
  sites2bgs_plusblockgroupdata_bysite[ , radius.miles := radius]

  #***  ###################################### #
  # LATITUDE and LONGITUDE added to results  ####

  if ("lat" %in% names(sites2states)) {
    results_bysite[sites2states, lat := lat, on = "ejam_uniq_id"]
  } else {
    results_bysite[ , lat := NA]
  }
  if ("lon" %in% names(sites2states)) {
    results_bysite[sites2states, lon := lon, on = "ejam_uniq_id"]
  } else {
    results_bysite[ , lon := NA]
  }
  # add those columns to overall and bybg, so the format is same for overall and bysite tables
  results_overall[ , lat := NA]
  results_overall[ , lon := NA]

  sites2bgs_plusblockgroupdata_bysite[ , lat := NA]
  sites2bgs_plusblockgroupdata_bysite[ , lon := NA]

  #***  ###################################### #

  # COLUMNS ORDER  ####

  # Put results columns in a more useful/ convenient order
  #
  # *** This sorting information could be extracted to be in mapheadernames instead of residing inside doaggregate()
  #
  ###  THEY COULD BE SORTED TO MATCH EJScreen COMMUNITY REPORT ORDER HERE OR ELSEWHERE
  ## TO DO SO HERE, COULD BE SORTED ONLY WITHIN EACH GROUP,
  ## *** e.g., names_e[table_order_variables(names_e)]
  ## or overall as well, e.g.:
  #    useful_column_order[table_order_variables(useful_column_order)]

  { # (can fold code here) ----------------------------------------\

    useful_column_order <- c(
      'id', 'ejam_uniq_id',
      'pop',           # '[or names_wts]',
      'sitename',
      'lon', 'lat', # do we want to make consistently lat,lon not lon,lat ??? ***
      'ST', 'statename', 'in_how_many_states', 'REGION',

      ## RATIOS to AVG (DEMOG and ENVT) ----------------------------------------\

      # if (calculate_ratios)  for D,Dsub,E
      names_these_ratio_to_avg,
      names_these_ratio_to_avg,
      names_these_ratio_to_state_avg,
      names_these_ratio_to_state_avg,

      # ------------------------------------------------------------------------------------- #

      ## RAW SCORES LIKE PERCENTAGES OR PPM:  ----------------------------------------\

      # RAW: residential populations

      names_d,   # Demog.Index, percent low income, etc.
      subs, # e.g., subs <- names_d_subgroups_nh  # or subs <-  names_d_subgroups,  like percent hispanic etc.
      ### D Special State versions for calculating Ratio to State or State Percentile !
      c("Demog.Index.State", "Demog.Index.Supp.State"),  # map_headernames$rname[map_headernames$varlist %in% "names_d_demogindexstate"],
      names_d_extra,  # pctpoor  which is not shown on community report but some users will want to have at least in output of ejamit() and maybe also from server (shiny app excel download)

      ## # Top of report  EXTRA residential population groups data
      names_community,   # "occupiedunits"      "pctmale"            "pctfemale"          "lifexyears"         "percapincome"       "pctownedunits"
      names_age, # "pctunder18" "pctover17"
      names_d_language,   #  "pctlan_spanish" etc. etc.
      names_d_languageli, #  "pctspanish_li" "pctie_li"      "pctapi_li"     "pctother_li"
      # # # API and blockgroupstats had no percentage data like pct_lan_spanish etc., though

      ## # Bottom of report  A mix of population group - LIKE / ENVT-LIKE / EJ-LIKE / on report
      names_health,         #  D   "pctdisability"    "lowlifex"         "rateheartdisease" "rateasthma"       "ratecancer"
      names_criticalservice, # D   "yesno_houseburden"    "yesno_transdis"       "yesno_fooddesert"     "pctnobroadband"       "pctnohealthinsurance"
      names_climate,      # E?  #  "pctflood"   "pctfire"    "pctfire30"  "pctflood30"

      ## RAW: ENVIRONMENTAL

      names_e,

      # Near Bottom of report - a mix of Demog/Envt/EJ-like
      # (no avg or pctile version of these)
      names_featuresinarea, # D not E          # "num_school"   "num_hospital" "num_church"
      names_flag,           # mix of D, E, EJ  # "yesno_tribal"    "yesno_airnonatt" "yesno_impwaters" "yesno_cejstdis"  "yesno_iradis"
      names_sitesinarea,    # E                # "count.NPL"      "count.TSDF"     "num_waterdis"   "num_airpoll"    "num_brownfield" "num_tri"

      ### SITE COUNTS and proximity (E-LIKE) from EJAM count of other sites near this site (re: people with 2+ near them)
      'sitecount_max', 'sitecount_unique', 'sitecount_overlapping', 'sitecount_avg',
      'distance_min', 'distance_min_avgperson',

      # (BUT put all EJ at the end? - only pctile and raw, not avg, not ratio)

      # ------------------------------------------------------------------------------------- #
      # US PERCENTILES

      names_d_pctile,
      names_d_subgroups_nh_pctile, names_d_subgroups_alone_pctile,

      #names_community_pctile,
      #names_age_pctile,
      #names_d_language_pctile, names_d_languageli_pctile,

      names_health_pctile,
      names_criticalservice_pctile,
      names_climate_pctile,

      names_e_pctile,

      # (BUT put all EJ at the end? - only pctile and raw, not avg, not ratio)

      # ------------------------------------------------------------------------------------- #
      # STATE PERCENTILES

      names_d_state_pctile,
      names_d_subgroups_nh_state_pctile, names_d_subgroups_alone_state_pctile,

      #names_community_state_pctile,
      #names_age_state_pctile,
      #names_d_language_state_pctile, names_d_languageli_state_pctile,

      names_health_state_pctile,
      names_criticalservice_state_pctile,
      names_climate_state_pctile,

      names_e_state_pctile,

      # (BUT put all EJ at the end? - only pctile and raw, not avg, not ratio)

      # ------------------------------------------------------------------------------------- #
      # US AVERAGES

      names_d_avg,
      names_d_subgroups_nh_avg, names_d_subgroups_alone_avg,

      #names_community_avg,
      #names_age_avg,
      #names_d_language_avg, names_d_languageli_avg,

      names_health_avg,
      names_criticalservice_avg,
      names_climate_avg,

      names_e_avg,

      # ------------------------------------------------------------------------------------- #
      # STATE AVERAGES

      names_d_state_avg,
      names_d_subgroups_nh_state_avg, names_d_subgroups_alone_state_avg,

      # names_community_state_avg,
      #  names_age_state_avg,
      # names_d_language_state_avg, names_d_languageli_state_avg,

      names_health_state_avg,
      names_criticalservice_state_avg,
      names_climate_state_avg,

      names_e_state_avg,

      # ------------------------------------------------------------------------------------- #

      ###  COUNTS (DEMOG only)

      names_d_count,
      names_d_subgroups_nh_count, names_d_subgroups_alone_count,  # NOT ESSENTIAL IN OUTPUT?
      names_d_other_count,   # most denominator counts - and  also pop which is already above and
      names_d_extra_count,  #  "ownedunits" "poor"
      names_community_count,
      names_age_count,
      names_d_language_count, names_d_languageli_count,

      # ------------------------------------------------------------------------------------- #

      ## SUMMARY INDEXES (if include_ejindexes=TRUE) ----------------------------------------\

      names_countabove, # EJ #  "count.ej.80up2.supp" "count.ej.80up2.supp"   "state.count.ej.80up.supp" "state.count.ej.80up"   "count.ej.80up.supp" "count.ej.80up"

      ### EJ RAW - NOT NEEDED (only report as percentiles not raw names_ej etc.) ###
      # NA

      ### EJ US PCTILE - 26 columns
      names_ej_pctile, names_ej_supp_pctile, #  ejnames_pctile,

      ### EJ STATE PCTILE - 26 columns
      names_ej_state_pctile, names_ej_supp_state_pctile, #

      # ------------------------------------------------------------------------------------- #

      ## GIS - BG counts, BLOCK counts , RADIUS  ----------------------------------------\

      #  # it will use whichever version of name is found
      'statLayerCount',      "bgcount_near_site", "bgcount_overall",    # count of blockgroups, as named in API vs in EJAM outputs
      'weightLayerCount', "blockcount_near_site", "blockcount_overall",  # count of blocks, as named in API vs in EJAM outputs

      'radius', 'radius.miles' # it will use whichever version of name is found

      # ------------------------------------------------------------------------------------- #
    )

    useful_column_order <- collapse::funique(useful_column_order)

  } # (can fold code here) ----------------------------------------\##################################################### #

  # retain all the columns now, but put 1st the ones specified by useful_column_order
  #  1 and 2  are used because/in case there are differences in how overall and by site refer to a stat like "bgcount_near_site" vs "bgcount_overall"

  useful_column_order1 <- c(useful_column_order[useful_column_order %in% names(results_overall)], setdiff(names(results_overall), useful_column_order))
  data.table::setcolorder(results_overall, neworder = useful_column_order1)

  # useful_column_order2 <- c(useful_column_order[useful_column_order %in% names(results_bysite)], setdiff(names(results_bysite), useful_column_order))
  data.table::setcolorder(results_bysite, neworder = useful_column_order1)

  useful_column_order3 <- c(useful_column_order[useful_column_order %in% names(sites2bgs_plusblockgroupdata_bysite)], setdiff(names(sites2bgs_plusblockgroupdata_bysite), useful_column_order))
  data.table::setcolorder(sites2bgs_plusblockgroupdata_bysite, neworder = useful_column_order3)

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  ##################################################### #  ##################################################### #  ##################################################### #

  ##################### #
  # >>> OUTPUT OF DOAGGREGATE SPECIAL CASE ####
  # c('Demog.Index.Supp.State', 'Demog.Index.State')
  # results_overall$Demog.Index.Supp.State <- NA
  # results_overall$Demog.Index.State      <- NA
  # results_bysite$Demog.Index.Supp.State  <- NA
  # results_bysite$Demog.Index.State       <- NA
  # sites2bgs_plusblockgroupdata_bysite$ <- NA
  # sites2bgs_plusblockgroupdata_bysite$Demog.Index.State      <- NA
  # These get used to find pctiles and ratio/avg,
  # but then we may want to report raw scores as NA or at least just leave those out of the lists like names_d
  # to avoid showing 4 versions of Demog.Index raw unitless.
  ######################## #

  # COLUMNS RENAME ####

  longnames <- fixcolnames(names(results_overall), oldtype = 'r', newtype = 'long')

  ########################### #

  # Assemble list of results ####

  # SORT results_bysite output rows (sites) as they were in inputs ####
  # , ie n = 1:length(unique(ejam_uniq_id))
  results_bysite[original_order, n := n, on = "ejam_uniq_id"]
  setorder(results_bysite, n)
  results_bysite[, n := NULL]
  # dont need to sort results_bybg_people or other tables

  results <- list(
    results_overall = results_overall,  # each indicator
    results_bysite  = results_bysite,   # each indicator, at each site

    results_bybg_people = sites2bgs_plusblockgroupdata_bysite,  # each indicator, at each BG-site combo, not just each UNIQUE BG !!
    #  That allows one to see distrib within each demog at each site, not just overall,
    #  but need be careful when looking at that stat overall to not count some bgs twice. ?

    longnames = longnames,

    # results_summarized gets added here later, by batch.summarize() in ejamit() or app_server()

    # formatted gets added here later also

    # SEPARATE VARIABLES TO RETURN ALONE:
    count_of_blocks_near_multiple_sites = count_of_blocks_near_multiple_sites #,
    # blockcount_overall = blockcount_overall, # note already also in results_overall as a column now, so we dont need to duplicate it here
    # bgcount_overall = bgcount_overall        # note already also in results_overall as a column now, so we dont need to duplicate it here
  )
  ########################### #

  if (is.function(updateProgress)) {
    boldtext <- paste0('Computing results')
    updateProgress(message_main = boldtext, value = as.numeric(difftime(Sys.time(), start_time, units = "secs"))) #Value was 0.8 in non timer approach
  }
  # Show _overall in console, _bysite in viewer pane ####

  if (interactive() && !silentinteractive) { # false if using shiny web app

    if (!called_by_ejamit) {
      x <- as.list(results$results_overall)
      x <- data.frame(variable = names(x), overall = unlist(x))
      rownames(x) <- NULL
      x$longname <- results$longname
      x$longname <- substr(x$longname, 1, 40) # truncated only for dispaly in RStudio console
      x$overall <- round(x$overall, 3) # only for dispaly in RStudio console
      print(x) # print to console, 125 rows

      ## datatable by site in RStudio viewer pane
      print(structure.of.output.list(x, objectname = "Output of doaggregate()"))
    }
  }

  invisible(results)
  ##################################################### #  ##################################################### #  ##################################################### #
}
