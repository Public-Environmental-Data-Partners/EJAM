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

# ARCHIVE (frozen v3, ACS 2018-2022) image for ejam-archive.publicenvirodata.org.
# EJAM git ref to install: the annotated tag v3.2022.3-archive
# (commit 3d20f78f6a4774ece9146e838f2268b8d9f15fb5). It is v3.2022.3 (same
# Version, same data and analysis) plus #691's corrected links, so the archive
# app points at the archive API, archive EJSCREEN and the frozen v3.2022.3 docs
# instead of the current (v4) sites. Decided as G12 option B on 2026-10-29; see
# issues #676 (archive deploy settings) and #681 (plan). Never move that tag,
# and do not use the plain v3.2022.3 tag here: it has the current-site links.
ARG EJAM_VERSION=v3.2022.3-archive
ENV EJAM_VERSION=${EJAM_VERSION}

# Safety-net link settings from #676. Their values equal the archive tag's own
# DESCRIPTION fields (Config/EJAM/url_api and url_ejamdocs), so they change
# nothing unless something resolves URLs some other way. A task-definition
# environment variable with the same name overrides these.
ENV EJAM_API_BASEURL=https://api-archive.ejanalysis.com
ENV EJAM_DOCS_BASE_URL=https://public-environmental-data-partners.github.io/EJAM/v3.2022.3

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


# Optional: set to "internal" when building under emulation (e.g. amd64 on an
# Apple Silicon Mac), where the system tar fails with "Function not implemented"
# while unpacking GitHub archives. R then uses its built-in untar instead.
# Empty by default, so native amd64 builds (GitHub runners, EC2) are unchanged.
# Build-time only: ARG values are not kept in the running container's environment.
ARG TAR=
ARG R_INSTALL_TAR=
ARG R_BUILD_TAR=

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
# EJAMDATA_VERSION: pinned by default to v3.2022.3 -- the ejamdata release that
#   the v3.2022.3-archive tag requires (its DESCRIPTION `ejamdata_required_tag`
#   is v3.2022.3; ACS 2018-2022). Do not change it for the archive. Keep this in
#   sync with EJAM_VERSION when bumping releases; override with
#   --build-arg EJAMDATA_VERSION=vX.Y.Z. (An explicit empty string falls back to the
#   latest ejamdata release via the GitHub API below.)
ARG EJAMDATA_VERSION=v3.2022.3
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
#
# The start-up commands are in launch_archive.R (same folder as this Dockerfile):
# the fontconfig cache rebuild, the health-check responder on port 2001, and
# ejamapp(isPublic = TRUE) on port 2000, as before. The script also adds a notice
# above the app's header that links to the article on known problems in
# v3.2022.3. The notice is passed to ejamapp() as a setting, so the EJAM package
# and its v3.2022.3-archive tag are unchanged. To change the wording, edit
# launch_archive.R and rebuild this image.
COPY launch_archive.R /root/launch_archive.R
CMD ["Rscript", "/root/launch_archive.R"]

# NOTE on isPublic: this ARCHIVE image runs isPublic = TRUE, like PRODUCTION
# (prod-deploy): the streamlined public app most users see. (The DEV/staging
# server on dev-deploy runs the full private app, isPublic = FALSE, for RC
# testing; this branch was originally cut from dev-deploy.)