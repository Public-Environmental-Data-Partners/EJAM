FROM rocker/rstudio:latest

RUN apt-get update && apt-get install -y \
    curl \
    unzip \
    libcurl4-openssl-dev \
    libssl-dev \
    libxml2-dev \
    libudunits2-dev \
    libprotobuf-dev \
    protobuf-compiler \
    libproj-dev \
    libgdal-dev \
    libmagick++-dev \
    libnode-dev \
    texlive \
    texlive-latex-extra \
    texlive-fonts-extra \
    fontconfig \
    && rm -rf /var/lib/apt/lists/*

# Install Google Chrome stable (chromium-browser on Ubuntu 22.04+ is a snap stub — won't work in Docker)
RUN curl -fsSL https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o /tmp/chrome.deb && \
    apt-get update && apt-get install -y /tmp/chrome.deb && \
    rm /tmp/chrome.deb && \
    rm -rf /var/lib/apt/lists/*

# Wrapper adds --no-sandbox flags required when running as root in a container
RUN printf '#!/bin/bash\nexec /usr/bin/google-chrome-stable --no-sandbox --disable-setuid-sandbox --disable-dev-shm-usage "$@"\n' \
    > /usr/local/bin/chrome-wrapper && chmod +x /usr/local/bin/chrome-wrapper

# Point chromote/webshot2 (report map snapshot) AND pagedown (chrome_print, the
# PDF conversion) at the wrapper. Both env vars are needed and are read by
# different tools: chromote uses CHROMOTE_CHROME, pagedown uses PAGEDOWN_CHROME.
# Without PAGEDOWN_CHROME, pagedown::chrome_print() finds the raw
# /usr/bin/google-chrome-stable via its own find_chrome() and launches it WITHOUT
# --no-sandbox, so Chrome (running as root in the container) refuses to start and
# the PDF fails with "Cannot find headless Chrome after 20 attempts". The wrapper
# adds --no-sandbox / --disable-dev-shm-usage so Chrome starts.
ENV CHROMOTE_CHROME=/usr/local/bin/chrome-wrapper
ENV PAGEDOWN_CHROME=/usr/local/bin/chrome-wrapper

# Install AWS CLI v2
RUN curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "/tmp/awscliv2.zip" && \
    unzip /tmp/awscliv2.zip -d /tmp && \
    /tmp/aws/install && \
    rm -rf /tmp/awscliv2.zip /tmp/aws

ARG GITHUB_PAT

# EJAM git ref to install: the released tag v4.2024.1 (prod-deploy stays on
# v3.2022.3 until the v4 cutover). A workflow dispatch can override EJAM_VERSION for one build with
# a branch, tag, or commit SHA, e.g. to test a release candidate before it is
# tagged; the next push to this branch goes back to this pin.
ARG EJAM_VERSION=v4.2024.1
ENV EJAM_VERSION=${EJAM_VERSION}

# TEMPORARY (plan step 20 / C2 in #681): send the dev app's API-backed links
# (per-site Report links, url_ejamapi(), ejamapi()) to the v4 TEST API, which
# runs on the archive Cloud Run service until the cutover. Without this, the v4
# dev app would build links to the current production API, which still serves
# v3.2022.3, and mix data vintages. REMOVE this line after the cutover swap
# (plan step 31), when the archive service goes back to v3.2022.3.
ENV EJAM_API_BASEURL=https://ejamapi-archive-84652557241.us-central1.run.app

# TEMPORARY (plan step 20i in #681; remove at step 31): send the dev app's links
# into EJScreen to the test EJScreen site, which runs the same v4 data, instead of
# the live site, which still serves the 2018-2022 data until the January 2027 launch.
# EJAM 4.2024.1 reads this setting (see url_package()).
ENV EJAM_EJSCREEN_BASEURL=https://pedp-ejscreen-archive.azurewebsites.net/index.html

# Send the dev app's documentation links (the "EJSCREEN/EJAM Help" link in the
# header and "What is EJAM?" on the About page) to the /dev/ docs, which are
# rebuilt on every push to `development` and so describe the version being
# tested here. Without this, the dev app links to the docs root, which shows
# the current Latest release (v3.2022.3 until the v4 cutover). Unlike the API
# setting above, this one need not be removed at the cutover: the dev server
# runs the next version, and /dev/ documents the next version.
ENV EJAM_DOCS_BASE_URL=https://public-environmental-data-partners.github.io/EJAM/dev

WORKDIR /root

# Install R packages — sourced from DESCRIPTION Imports + runtime-relevant Suggests
# Explicit pre-install avoids the EJAM install having to resolve everything from scratch
# and improves Docker layer caching (this layer only rebuilds if the list changes).
RUN install2.r --error \
    \
    `# --- Spatial / geo ---` \
    s2 \
    sf \
    geojsonio \
    terra \
    units \
    sp \
    \
    `# --- Core data / tidyverse ---` \
    tidyverse \
    arrow \
    collapse \
    data.table \
    dplyr \
    tidyr \
    readxl \
    writexl \
    openxlsx \
    \
    `# --- HTTP / GitHub ---` \
    curl \
    httr2 \
    gh \
    piggyback \
    \
    `# --- Shiny / UI ---` \
    shiny \
    shinycssloaders \
    shinydisconnect \
    shinyjs \
    golem \
    htmltools \
    htmlwidgets \
    DT \
    rhandsontable \
    leaflet \
    leaflet.extras \
    leaflet.extras2 \
    plotly \
    viridis \
    ggplot2 \
    ggridges \
    \
    `# --- Reporting ---` \
    rmarkdown \
    knitr \
    gt \
    pagedown \
    webshot \
    webshot2 \
    \
    `# --- Utilities ---` \
    fs \
    glue \
    magrittr \
    methods \
    jsonlite \
    XML \
    desc \
    pkgload \
    config \
    pdist \
    SearchTrees \
    \
    `# --- Census / geographic data ---` \
    tidycensus \
    tigris \
    tidygeocoder \
    rnaturalearth \
    mapview \
    \
    `# --- Suggests (runtime-relevant) ---` \
    beepr \
    fipio \
    rvest \
    remotes \
    \
    `# --- Legacy / extra (not in DESCRIPTION but kept for compatibility) ---` \
    DBI \
    RMySQL \
    pins \
    \
    && rm -rf /tmp/downloaded_packages /tmp/*.rds

# GitHub packages
RUN R -e "remotes::install_github('ericnost/AOI')" && \
    R -e "remotes::install_github('hrbrmstr/hrbrthemes')" && \
    rm -rf /tmp/downloaded_packages /tmp/*.rds

# Install the EJAM package from its pinned GitHub release tag (EJAM is a public
# repo, so no token is needed). Installing a released tag -- rather than the local
# build context -- makes the deployed version explicit and reproducible. The
# package's data/*.rda ship in the release tarball; the large ejamdata arrow files
# are fetched separately below. (Container entrypoint runs the installed
# EJAM::ejamapp(), so no local app source is needed in the image.)
RUN R -e "remotes::install_github(paste0('Public-Environmental-Data-Partners/EJAM@', Sys.getenv('EJAM_VERSION')), dependencies = TRUE, upgrade = 'never')" && \
    rm -rf /tmp/downloaded_packages /tmp/*.rds

# Download ejamdata arrow files from GitHub release
# Must run AFTER the EJAM package install so the data/ folder is not overwritten by the installer
# EJAMDATA_VERSION: pinned by default to v4.2024.0 -- the ejamdata release that
#   EJAM v4.2024.1 requires (its DESCRIPTION `ejamdata_required_tag`; the data did
#   not change from EJAM v4.2024.0). Keep this in
#   sync with EJAM_VERSION when bumping releases; override with
#   --build-arg EJAMDATA_VERSION=vX.Y.Z. (An explicit empty string falls back to the
#   latest ejamdata release via the GitHub API below.)
ARG EJAMDATA_VERSION=v4.2024.0
RUN RESOLVED_VERSION="${EJAMDATA_VERSION:-$(curl -fsSL \
      -H "Authorization: token ${GITHUB_PAT}" \
      "https://api.github.com/repos/Public-Environmental-Data-Partners/ejamdata/releases/latest" \
      | grep '"tag_name"' | head -1 | cut -d'"' -f4)}" && \
    echo "==> Downloading ejamdata ${RESOLVED_VERSION}" && \
    mkdir -p /usr/local/lib/R/site-library/EJAM/data && \
    for FILE in blockpoints blockwts quaddata bgej bgid2fips blockid2fips frs frs_by_programid frs_by_naics frs_by_sic frs_by_mact; do \
      curl -fSL \
        -H "Authorization: token ${GITHUB_PAT}" \
        -H "Accept: application/octet-stream" \
        "https://github.com/Public-Environmental-Data-Partners/ejamdata/releases/download/${RESOLVED_VERSION}/${FILE}.arrow" \
        -o "/usr/local/lib/R/site-library/EJAM/data/${FILE}.arrow"; \
    done && \
    echo "${RESOLVED_VERSION}" > /usr/local/lib/R/site-library/EJAM/data/ejamdata_version.txt

EXPOSE 2000 2001

WORKDIR /root
# EJAM v3.x exports ejamapp() as the app launcher; run_app() is no longer exported
# (calling it here made every ECS task exit 1 with "'run_app' is not an exported
# object from 'namespace:EJAM'"). ejamapp(isPublic=...) is supported and its
# options= list is passed to shinyApp() for host/port.
# Rebuild the fontconfig cache when the container starts (#621). The cache baked
# into the image at build time did not match the font files once the image ran on
# ECS Fargate: "sans" resolved to EBGaramond-Initials.woff (a decorative
# capitals-only font from texlive-fonts-extra), so chart text drawn by R came out
# as boxes. The same image was fine under plain docker. A fresh cache takes a few
# seconds and always matches the files actually present.
CMD ["R", "-e", "system('fc-cache -r'); httpuv::startServer('0.0.0.0', 2001, list(call = function(req) { list(status = 200, body = 'OK', headers = list('Content-Type' = 'text/plain')) })); library(EJAM); EJAM::ejamapp(isPublic = FALSE, options = list(host = '0.0.0.0', port = 2000))"]

# NOTE on isPublic: the DEV/staging server runs the FULL (private) app
# (isPublic = FALSE) so RC testing exercises all features. PRODUCTION
# (prod-deploy) runs isPublic = TRUE (the streamlined public app most users
# see). Confirm which mode you want each time you deploy here -- see the
# reminder in .github/workflows/deploy-dev.yaml.