## tests for memory_container_limit_bytes(), memory_ecs_task_limit_bytes(), memory_cap_for_app(), analysis_error_message(), analysis_error_reason(), analysis_step_in_app()

test_that("memory_container_limit_bytes() reads cgroup v2 and v1 limits", {
  withr::local_envvar(c(ECS_CONTAINER_METADATA_URI_V4 = NA)) # these checks are about the cgroup files alone
  v2 <- withr::local_tempfile(lines = "6442450944")
  expect_equal(memory_container_limit_bytes(files = v2), 6442450944)

  v2_nolimit <- withr::local_tempfile(lines = "max")
  expect_true(is.na(memory_container_limit_bytes(files = v2_nolimit)))

  v1_nolimit <- withr::local_tempfile(lines = "9223372036854771712")
  expect_true(is.na(memory_container_limit_bytes(files = v1_nolimit)))

  # first file missing, second has a limit
  v1 <- withr::local_tempfile(lines = "7516192768")
  expect_equal(memory_container_limit_bytes(files = c(tempfile(), v1)), 7516192768)

  expect_true(is.na(memory_container_limit_bytes(files = tempfile())))
})

# stand-in for the AWS ECS task metadata endpoint: the file:// address of a folder holding a file called "task"
as_file_uri <- function(folder) {
  paste0("file://", if (.Platform$OS.type == "windows") "/" else "", normalizePath(folder, winslash = "/"))
}

test_that("memory_ecs_task_limit_bytes() reads the task memory limit that AWS ECS reports", {
  ecs <- withr::local_tempdir()
  writeLines('{"Cluster": "x", "Limits": {"CPU": 1, "Memory": 6144}, "Containers": []}', file.path(ecs, "task"))
  expect_equal(memory_ecs_task_limit_bytes(as_file_uri(ecs)), 6144 * 1024^2)
  expect_equal(memory_ecs_task_limit_bytes(paste0(as_file_uri(ecs), "/")), 6144 * 1024^2)

  expect_true(is.na(memory_ecs_task_limit_bytes("")))
  expect_true(is.na(memory_ecs_task_limit_bytes(NA)))
  expect_true(is.na(memory_ecs_task_limit_bytes(paste0(as_file_uri(ecs), "/nothing-here")))) # nothing answers there

  nolimit <- withr::local_tempdir()
  writeLines('{"Cluster": "x", "Limits": {"CPU": 1}}', file.path(nolimit, "task"))
  expect_true(is.na(memory_ecs_task_limit_bytes(as_file_uri(nolimit))))
  notjson <- withr::local_tempdir()
  writeLines("not found", file.path(notjson, "task"))
  expect_true(is.na(memory_ecs_task_limit_bytes(as_file_uri(notjson))))
})

test_that("memory_container_limit_bytes() uses the ECS task limit when the container itself has none", {
  ecs <- withr::local_tempdir()
  writeLines('{"Limits": {"CPU": 1, "Memory": 6144}}', file.path(ecs, "task"))
  # as on AWS Fargate with memory set only for the task: the cgroup file says "max"
  v2_nolimit <- withr::local_tempfile(lines = "max")
  expect_equal(memory_container_limit_bytes(files = v2_nolimit, ecs_metadata_uri = as_file_uri(ecs)), 6144 * 1024^2)
  v1_nolimit <- withr::local_tempfile(lines = "9223372036854771712")
  expect_equal(memory_container_limit_bytes(files = v1_nolimit, ecs_metadata_uri = as_file_uri(ecs)), 6144 * 1024^2)
  expect_equal(memory_container_limit_bytes(files = tempfile(), ecs_metadata_uri = as_file_uri(ecs)), 6144 * 1024^2)
  # a limit on the container itself comes first
  v2 <- withr::local_tempfile(lines = "4294967296")
  expect_equal(memory_container_limit_bytes(files = v2, ecs_metadata_uri = as_file_uri(ecs)), 4294967296)
  # no limit anywhere
  expect_true(is.na(memory_container_limit_bytes(files = v2_nolimit, ecs_metadata_uri = "")))
})

test_that("memory_cap_for_app() does nothing without a limit, or when R_MAX_VSIZE is set, or when the cap is too low", {
  withr::local_envvar(c(R_MAX_VSIZE = NA))
  before <- mem.maxVSize()
  expect_true(is.na(memory_cap_for_app(limit_bytes = NA, quiet = TRUE)))
  expect_true(is.na(memory_cap_for_app(limit_bytes = 1 * 1024^3, reserve_gb = 3, quiet = TRUE))) # cap would be negative
  expect_equal(mem.maxVSize(), before)

  withr::local_envvar(c(R_MAX_VSIZE = "100Gb"))
  expect_true(is.na(memory_cap_for_app(cap_gb = 50, quiet = TRUE)))
  expect_equal(mem.maxVSize(), before)
})

test_that("memory_cap_for_app() sets the cap to the container limit minus the reserve", {
  withr::local_envvar(c(R_MAX_VSIZE = NA))
  before <- mem.maxVSize()
  withr::defer(mem.maxVSize(before))
  inuse_gb <- sum(gc()[, 2]) / 1024
  # a cap far above what this R session uses, so the rest of the tests are not affected
  limit_gb <- ceiling(inuse_gb) + 103
  expect_message(capped <- memory_cap_for_app(limit_bytes = limit_gb * 1024^3, reserve_gb = 3), "memory cap")
  expect_equal(capped, limit_gb - 3)
  expect_equal(mem.maxVSize(), (limit_gb - 3) * 1024)
})

test_that("analysis_error_message() explains a memory error in plain language", {
  memerr <- simpleError("vector memory limit of 3.0 Gb reached, see mem.maxVSize()")
  expect_match(analysis_error_message(memerr), "needs more memory than this server allows")
  other <- simpleError("boom")
  expect_match(analysis_error_message(other), "stopped because of an error: boom")
})

test_that("analysis_step_in_app() returns the value, or a plain-language failure, and lets validate()/req() through", {
  expect_equal(analysis_step_in_app(1 + 1), 2)
  expect_message(
    failed <- analysis_step_in_app(stop("vector memory limit of 3.0 Gb reached, see mem.maxVSize()"), step = "buffering"),
    "buffering stopped with an error in the web app"
  )
  expect_s3_class(failed, "analysis_failed")
  expect_match(failed$message, "needs more memory than this server allows")
  expect_equal(failed$reason, "memory_limit")
  expect_equal(failed$step, "buffering")
  expect_message(other <- analysis_step_in_app(stop("boom"), step = "ejamit()"), "boom")
  expect_equal(other$reason, "error")
  expect_error(analysis_step_in_app(shiny::req(FALSE)), class = "shiny.silent.error")
})
