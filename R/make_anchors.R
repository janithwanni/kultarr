#' Make anchors
#'
#' This function is the main entrypoint that generates anchors by running a Breadth First Search algorithm
#'
#' @param dataset Dataset to use containing predictors and response variables.
#' @param cols Columns of interest
#' @param instance A tibble row containing the instance to interpret, can be a dataframe containing multiple rows
#' @param model_func Function that gives takes in any data and the model to give predictions
#' @param class_col Name of factor column containing class of interest
#' @param n_bins Number of bins used for binning the perturbation distribution. A higher bin size would make granular anchors but will increase computation time.
#' @param seed Numeric. Seed to ensure that the results stay consistent
#' @param verbose Logical. Whether to print out diagnostics of the algorithm
#' @param parallel Logical. Whether to use parallel processing. Default set to FALSE.
#' @param progress Logical. Whether to show a bar progress bar when performing parallel computation
#' @param perturb_distance Numeric. The distance from the given instance to start creating perturbations
#' @param perturb_step Numeric. The step size to create the grid of points around the given instance
#' @param instance_lbls Character. A vector of labels to be used in the result. Needs to have length equal to number of rows in instance
#' @param search Character. How the boxes are searched. `"exhaustive"` (default) scores every combination of cutpoints and always finds the best box, but its cost grows as roughly `(n_bins / 2)^(2p)` for `p` columns. `"refine"` searches a coarse grid of cutpoints and then repeatedly halves the spacing around the best box. `"coordinate"` starts from the best box of a coarse grid and moves one bound at a time to its best cutpoint until no bound moves. `"refine"` and `"coordinate"` are deterministic and scale to large `n_bins` or many columns, but may return a box with a lower reward than `"exhaustive"`.
#' @param prune Logical. Whether to drop cutpoints that can never give the best box before searching. This never changes the best reward and makes large `n_bins` cheaper. Default set to TRUE.
#'
#' @return A `kultarr_anchors` object: a list with
#'   * `final_anchor`: the lower and upper bound of each anchor, one pair of
#'     rows per instance, with its reward, precision and coverage.
#'   * `reward_history`: the reward, precision and coverage of every box
#'     scored. `node_tag` gives, for each bound, the index of its cutpoint
#'     among the kept cutpoints; [anchor_history()] decodes it into bounds.
#'   * `perturbs`: the perturbation grid with the model's predictions.
#'   * `perturb_bounds`: the extent of the perturbation grid (the
#'     neighbourhood).
#'   * `instance`: the instances that were explained.
#'   * `cutpoints`: every candidate cutpoint and whether pruning kept it; see
#'     [anchor_cutpoints()].
#'   * `target`: the model's prediction at each instance.
#'   * `settings`: the arguments the anchors were built with.
#'
#'   Print the object for a readable summary of each rule, and see
#'   [anchor_table()], [as_rule()] and [evaluate_anchor()] to inspect it.
#' @examples
#' set.seed(145)
#'
#' # A small dataset containing the response column.
#' dataset <- data.frame(
#'   x = runif(50),
#'   y = runif(50)
#' )
#'
#' dataset$class <- ifelse(
#'   dataset$x + dataset$y > 1,
#'   "high",
#'   "low"
#' )
#'
#' # Model function used to predict the class of new observations.
#' model_func <- function(data) {
#'   ifelse(data$x + data$y > 1, "high", "low")
#' }
#'
#' # Select one observation to explain.
#' instance <- dataset[1, c("x", "y")]
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = instance,
#'   model_func = model_func,
#'   class_col = "class",
#'   n_bins = 2,
#'   seed = 145
#' )
#'
#' # Printing the result shows each anchor as a rule.
#' result
#'
#' # The bounds and the search are stored as tables.
#' result$final_anchor
#' anchor_table(result)
#' @export
make_anchors <- function(
  dataset,
  cols,
  instance,
  model_func,
  class_col,
  n_bins = 4,
  seed = 145,
  verbose = FALSE,
  parallel = FALSE,
  progress = FALSE,
  perturb_distance = 0.1,
  perturb_step = 0.01,
  instance_lbls = NULL,
  search = c("exhaustive", "refine", "coordinate"),
  prune = TRUE
) {
  search <- match.arg(search)
  # TODO: Assert if instance is a dataframe and has more than 0 rows
  if (progress) {
    p <- progressr::progressor(steps = nrow(instance))
  }
  rlang::local_options(kultarr.verbose = verbose)

  # bin_edges <- define_bin_edges(dataset, cols, n_bins)
  if (isit("verbose")) {
    logger::log_info("setting up bin edges")
  }
  # print(bin_edges)

  if (is.null(instance_lbls)) {
    instance_lbls <- seq_len(nrow(instance))
  }

  if (parallel) {
    future::plan("multisession")
    final_bounds <- furrr::future_map(
      seq_len(nrow(instance)),
      function(i) {
        if (progress) {
          p()
        }
        inst <- instance[i, ]
        make_single_anchor(
          dataset = dataset,
          cols = cols,
          inst,
          model_func = model_func,
          class_col = class_col,
          n_bins = n_bins,
          seed = seed,
          perturb_distance = perturb_distance,
          perturb_step = perturb_step,
          instance_lbl = instance_lbls[i],
          search = search,
          prune = prune
        )
      },
      .options = furrr::furrr_options(seed = seed)
    )
  } else {
    future::plan("sequential")
    final_bounds <- purrr::map(
      seq_len(nrow(instance)),
      function(i) {
        if (progress) {
          p()
        }
        inst <- instance[i, ]
        make_single_anchor(
          dataset = dataset,
          cols = cols,
          inst,
          model_func = model_func,
          class_col = class_col,
          n_bins = n_bins,
          seed = seed,
          perturb_distance = perturb_distance,
          perturb_step = perturb_step,
          instance_lbl = instance_lbls[i],
          search = search,
          prune = prune
        )
      }
    )
  }
  new_kultarr_anchors(list(
    final_anchor = final_bounds |> purrr::map_dfr(~ .x[["final_anchor"]]),
    reward_history = final_bounds |> purrr::map_dfr(~ .x[["history"]]),
    perturbs = final_bounds |> purrr::map_dfr(~ .x[["perturbs"]]),
    perturb_bounds = final_bounds |> purrr::map_dfr(~ .x[["perturb_bounds"]]),
    instance = final_bounds |> purrr::map_dfr(~ .x[["instance"]]),
    cutpoints = final_bounds |> purrr::map_dfr(~ .x[["cutpoints"]]),
    target = final_bounds |> purrr::map_dfr(~ .x[["target"]]),
    settings = list(
      cols = cols,
      class_col = class_col,
      n_bins = n_bins,
      perturb_distance = perturb_distance,
      perturb_step = perturb_step,
      search = search,
      prune = prune,
      seed = seed
    )
  ))
}

#' @keywords internal
#' @noRd
make_single_anchor <- function(
  dataset,
  cols,
  instance,
  model_func,
  class_col,
  n_bins = 4,
  seed = 145,
  perturb_distance = 0.1,
  perturb_step = 0.01,
  instance_lbl = NULL,
  search = "exhaustive",
  prune = TRUE
) {
  target <- as.character(model_func(instance[, c(cols)]))
  perturbs <- generate_perturbations(
    dataset,
    instance,
    cols,
    perturb_distance,
    perturb_step
  )
  # perturbs[instance, cols] <- dataset[instance, cols]
  bin_edges <- define_bin_edges(perturbs, cols, n_bins)
  state_space <- generate_environment(
    perturbs,
    instance,
    cols,
    bin_edges
  )
  preds <- model_func(perturbs[, cols])
  hits <- as.character(preds) == target
  full_space <- state_space
  if (prune) {
    state_space <- prune_state_space(perturbs, cols, state_space, hits)
  }
  bfs_results <- run_bfs(
    perturbs,
    state_space,
    cols,
    hits = hits,
    search = search
  )

  final_bounds <- bfs_results[["final_anchor"]]
  if (!validate_bound(final_bounds, cols, instance[, cols])) {
    cli::cli_alert_warning("Found an invalid bound")
    # print(final_bounds) final_bounds <- rep(1, 2 * length(cols)) |>
    # envir_to_bounds(state_space, cols)
  }
  lower_bound <- final_bounds |> dplyr::select(tidyselect::ends_with("_l"))
  colnames(lower_bound) <- gsub("_l$", "", colnames(lower_bound))
  upper_bound <- final_bounds |> dplyr::select(tidyselect::ends_with("_u"))
  colnames(upper_bound) <- gsub("_u$", "", colnames(upper_bound))

  if (is.null(instance_lbl)) {
    instance_lbl <- uuid::UUIDgenerate(use.time = TRUE)
  }

  anchor_df <- rbind(
    lower_bound |> dplyr::mutate(bound = "lower"),
    upper_bound |> dplyr::mutate(bound = "upper")
  ) |>
    dplyr::mutate(id = instance_lbl, .before = 1) |>
    dplyr::mutate(
      reward = final_bounds$reward,
      prec = final_bounds$prec,
      cover = final_bounds$cover
    )

  perturb_bounds <- rbind(
    perturbs |>
      dplyr::summarise(dplyr::across(tidyselect::all_of(cols), min)) |>
      dplyr::mutate(bound = "lower"),
    perturbs |>
      dplyr::summarise(dplyr::across(tidyselect::all_of(cols), max)) |>
      dplyr::mutate(bound = "upper")
  ) |>
    dplyr::mutate(id = instance_lbl, .before = 1)

  return(
    list(
      final_anchor = anchor_df,
      history = bfs_results[["reward_history"]] |>
        dplyr::mutate(id = instance_lbl),
      perturbs = perturbs |>
        dplyr::mutate(id = instance_lbl, preds = preds),
      perturb_bounds = perturb_bounds,
      instance = tibble::as_tibble(instance[, cols, drop = FALSE]) |>
        dplyr::mutate(id = instance_lbl, .before = 1),
      cutpoints = cutpoint_table(full_space, state_space, cols) |>
        dplyr::mutate(id = instance_lbl, .before = 1),
      target = tibble::tibble(id = instance_lbl, target = target)
    )
  )
}

#' Tabulate the candidate cutpoints of one anchor
#'
#' @param full_space Output of `generate_environment()` before pruning.
#' @param state_space The state space the search ran on (after pruning).
#' @param cols Columns of interest.
#'
#' @return A tibble with one row per candidate cutpoint: the `feature`, the
#'   `side` (`"lower"` or `"upper"`), its `rank` counted outward from the
#'   instance, its `value`, whether it was `kept` by pruning and its `index`
#'   among the kept cutpoints of that bound, which is the number used in the
#'   `node_tag` of the reward history.
#' @keywords internal
#' @noRd
cutpoint_table <- function(full_space, state_space, cols) {
  purrr::map_dfr(cols, function(col) {
    purrr::map_dfr(c(lower = "_l", upper = "_u"), function(suffix) {
      values <- full_space[[paste0(col, suffix)]]
      index <- match(values, state_space[[paste0(col, suffix)]])
      tibble::tibble(
        feature = col,
        rank = seq_along(values),
        value = values,
        kept = !is.na(index),
        index = index
      )
    }, .id = "side")
  }) |>
    dplyr::relocate("side", .after = "feature")
}
