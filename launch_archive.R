# Start-up script for the ARCHIVE EJAM web app (v3.2022.3-archive).
# It replaces the one-line R command that used to be in the Dockerfile CMD, and
# adds a notice above the app's header that links to the article on known
# problems in v3.2022.3. Nothing in the EJAM package changes: the notice is
# passed in as the html_header_fmt setting, and a setting passed to ejamapp()
# takes priority over the package default.
#
# To change the wording: edit the text below, merge, and redeploy this image.

# Rebuild the fontconfig cache when the container starts (#621).
system("fc-cache -r")

# Health-check responder on port 2001.
httpuv::startServer("0.0.0.0", 2001, list(call = function(req) {
  list(status = 200, body = "OK", headers = list("Content-Type" = "text/plain"))
}))

library(EJAM)

archive_notice <- shiny::HTML('
<div id="archiveBanner" role="note" style="background:#e7f6f8; border-left:8px solid #00bde3; padding:10px 30px; font-size:14px; line-height:1.4;">
  <b>Archived version (v3.2022.3).</b> Some results from this version are known to be wrong,
  mainly for polygons, cities, counties and ZIP codes, and for places sent here from EJSCREEN.
  They are fixed in the current version of EJAM but not in this archive. See
  <a href="https://public-environmental-data-partners.github.io/EJAM/v3.2022.3/articles/known-problems.html"
     target="_blank" rel="noopener">Problems in v3.2022.3 data or results</a>.
</div>')

# The package's own page header, as the public app builds it.
default_header <- EJAM:::get_global_defaults_or_user_options(list(isPublic = TRUE))$html_header_fmt

# print() runs the app; it is explicit so the script works under Rscript and R -f alike.
print(EJAM::ejamapp(
  isPublic = TRUE,
  html_header_fmt = shiny::tagList(archive_notice, default_header),
  options = list(host = "0.0.0.0", port = 2000)
))
