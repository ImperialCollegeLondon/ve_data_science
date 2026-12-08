test_that("sensitivity inputs combine fungal CNP components", {
  script <- parse(here::here(
    "analysis/soil/sensitivity/input_data/build_data_sensitivity.R"
  ))
  assignment <- function(name) {
    matches <- vapply(
      script,
      function(expr) {
        is.call(expr) &&
          identical(expr[[1]], as.name("<-")) &&
          identical(expr[[2]], as.name(name))
      },
      logical(1)
    )
    expect_equal(sum(matches), 1)
    script[[which(matches)]]
  }

  pools <- c(
    "soil_cnp_pool_lmwc",
    "soil_cnp_pool_maom",
    "soil_cnp_pool_pom",
    "soil_cnp_pool_necromass",
    "fungal_fruiting_bodies_cnp",
    "litter_pool_above_metabolic_cnp",
    "litter_pool_below_metabolic_cnp",
    "litter_pool_above_structural_cnp",
    "litter_pool_below_structural_cnp",
    "litter_pool_woody_cnp"
  )
  columns <- as.vector(outer(pools, c("C", "N", "P"), paste, sep = "_"))
  mat <- matrix(seq_len(2 * length(columns)), nrow = 2)
  colnames(mat) <- columns

  env <- new.env(parent = baseenv())
  env$mat <- mat
  env$mutate <- dplyr::mutate
  env$pmap <- purrr::pmap
  eval(assignment("merge_triplet"), envir = env)
  eval(assignment("sobol_df"), envir = env)

  fungal_columns <- paste0("fungal_fruiting_bodies_cnp_", c("C", "N", "P"))
  expect_false(any(fungal_columns %in% names(env$sobol_df)))
  expect_identical(
    env$sobol_df$fungal_fruiting_bodies_cnp[[1]],
    unname(mat[1, fungal_columns])
  )
  expect_identical(
    env$sobol_df$fungal_fruiting_bodies_cnp[[2]],
    unname(mat[2, fungal_columns])
  )
})
