#' Mark a list as the result of `make_anchors()`
#' @keywords internal
#' @noRd
new_kultarr_anchors <- function(x) {
  structure(x, class = "kultarr_anchors")
}

#' Abort unless `result` is the result of `make_anchors()`
#' @keywords internal
#' @noRd
check_result <- function(result, arg = "result") {
  if (!is_anchor_result(result)) {
    cli::cli_abort("{.arg {arg}} must be the result of {.fn make_anchors}")
  }
  invisible(result)
}

#' Abort unless `result` stores what a function needs
#'
#' Results made with kultarr 2.0.0 or earlier do not store the cutpoints, the target
#' class or the settings.
#' @keywords internal
#' @noRd
check_stored <- function(result, element, fn) {
  if (is.null(result[[element]])) {
    cli::cli_abort(c(
      "{.fn {fn}} needs the {.field {element}} element of the result",
      "i" = "Rebuild the anchors with {.fn make_anchors} from a kultarr version later than 2.0.0"
    ))
  }
  invisible(result)
}

#' The model's prediction at the instance of an anchor, or `NULL`
#' @keywords internal
#' @noRd
anchor_target <- function(result, id) {
  if (is.null(result$target)) {
    return(NULL)
  }
  as.character(result$target$target[result$target$id == id])
}

#' Format numbers for rule text
#' @keywords internal
#' @noRd
fmt_num <- function(x, digits) {
  trimws(formatC(signif(x, digits), digits = digits, format = "fg"))
}

#' Text of the rule of one anchor
#' @keywords internal
#' @noRd
rule_text <- function(result, id, digits = 3) {
  tbl <- anchor_table(result, id)
  restricted <- tbl[tbl$restricted, ]
  free <- tbl$feature[!tbl$restricted]
  conds <- if (nrow(restricted) == 0) {
    "anywhere in the neighbourhood"
  } else {
    paste(
      sprintf(
        "%s < %s < %s",
        fmt_num(restricted$lower, digits),
        restricted$feature,
        fmt_num(restricted$upper, digits)
      ),
      collapse = " AND "
    )
  }
  text <- paste("IF", conds)
  target <- anchor_target(result, id)
  if (length(target) == 1) {
    text <- paste(text, "THEN predict", target)
  }
  if (length(free) > 0 && nrow(restricted) > 0) {
    text <- paste0(text, " (", paste(free, collapse = ", "), " unrestricted)")
  }
  text
}

#' Bounds of each anchor, one row per feature
#'
#' @description
#' `anchor_table()` lays out the anchors of a [make_anchors()] result in a
#' tidy table, with one row per anchor and feature. Next to the bounds of the
#' anchor it gives the extent of the neighbourhood the anchor was searched in,
#' the anchor-based importance of the feature (see [anchor_importance()]) and
#' whether the anchor restricts the feature at all.
#'
#' @param result The result of a [make_anchors()] call.
#' @param id Anchor ids to keep. Defaults to all anchors.
#' @param cols Features to keep. Defaults to all features of the anchor.
#'
#' @return A tibble with the columns
#'   * `id`, `feature`: the anchor and the feature.
#'   * `x0`: the value of the feature at the explained instance.
#'   * `lower`, `upper`: the bounds of the anchor. A point is inside the
#'     anchor when `lower < x < upper`.
#'   * `nb_lower`, `nb_upper`: the extent of the neighbourhood.
#'   * `importance`: `1 - (upper - lower) / (nb_upper - nb_lower)`, with the
#'     anchor clipped to the neighbourhood first.
#'   * `restricted`: `FALSE` when the anchor spans the whole neighbourhood
#'     along the feature, so the rule does not depend on it.
#' @seealso [anchor_importance()], [as_rule()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1:2, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4
#' )
#' anchor_table(result)
#' @export
anchor_table <- function(result, id = NULL, cols = NULL) {
  check_result(result)
  cols <- resolve_cols(result, cols)
  purrr::map_dfr(resolve_ids(result, id), function(i) {
    b <- anchor_bounds(result, i, cols)
    nb_width <- b$nb_upper - b$nb_lower
    # Bin edges can lie just outside the neighbourhood, so the anchor is
    # clipped to it before comparing side lengths
    anchor_width <- pmin(b$upper, b$nb_upper) - pmax(b$lower, b$nb_lower)
    importance <- unname(1 - anchor_width / nb_width)
    importance[nb_width == 0] <- NA_real_
    x0 <- if (is.null(b$instance)) NA_real_ else unname(b$instance[cols])
    tibble::tibble(
      id = i,
      feature = cols,
      x0 = x0,
      lower = unname(b$lower),
      upper = unname(b$upper),
      nb_lower = unname(b$nb_lower),
      nb_upper = unname(b$nb_upper),
      importance = importance,
      restricted = !is.na(importance) & importance > 1e-9
    )
  })
}

#' @export
print.kultarr_anchors <- function(x, n = 5, digits = 3, ...) {
  ids <- resolve_ids(x)
  cols <- anchor_features(x)
  cat(sprintf(
    "<kultarr_anchors> %d anchor%s on %s\n",
    length(ids),
    if (length(ids) == 1) "" else "s",
    paste(cols, collapse = ", ")
  ))
  s <- x$settings
  if (!is.null(s)) {
    cat(sprintf(
      "radius %s, step %s, %s bins, %s search%s\n",
      format(s$perturb_distance),
      format(s$perturb_step),
      format(s$n_bins),
      s$search,
      if (isTRUE(s$prune)) ", pruned" else ""
    ))
  }
  n_boxes <- table(x$reward_history$id)
  for (i in utils::head(ids, n)) {
    a <- x$final_anchor[x$final_anchor$id == i, ][1, ]
    cat(sprintf("\n[%s] %s\n", format(i), rule_text(x, i, digits)))
    cat(sprintf(
      "    precision %s | coverage %s | reward %s | %s boxes scored\n",
      fmt_num(a$prec, digits),
      fmt_num(a$cover, digits),
      fmt_num(a$reward, digits),
      format(unname(n_boxes[as.character(i)]), big.mark = ",")
    ))
  }
  if (length(ids) > n) {
    cat(sprintf("\n... and %d more anchors\n", length(ids) - n))
  }
  invisible(x)
}

#' Summarise the anchors of a `make_anchors()` result
#'
#' @param object The result of a [make_anchors()] call.
#' @param digits Significant digits of the numbers in the rule text.
#' @param ... Unused.
#'
#' @return A tibble with one row per anchor: its `id`, the `target` class
#'   predicted at the instance, the precision `prec`, coverage `cover` and
#'   `reward` of the anchor on the perturbations, the number of boxes the
#'   search scored (`n_boxes`), the number of features the anchor restricts
#'   (`n_restricted`) and the anchor as a `rule` in words.
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1:2, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4
#' )
#' summary(result)
#' @export
summary.kultarr_anchors <- function(object, digits = 3, ...) {
  tbl <- anchor_table(object)
  purrr::map_dfr(resolve_ids(object), function(i) {
    a <- object$final_anchor[object$final_anchor$id == i, ][1, ]
    target <- anchor_target(object, i)
    tibble::tibble(
      id = i,
      target = if (length(target) == 1) target else NA_character_,
      prec = a$prec,
      cover = a$cover,
      reward = a$reward,
      n_boxes = sum(object$reward_history$id == i),
      n_restricted = sum(tbl$restricted[tbl$id == i]),
      rule = rule_text(object, i, digits)
    )
  })
}

#' Turn an anchor into a rule
#'
#' @description
#' `as_rule()` turns an anchor found by [make_anchors()] into an [anchors]
#' rule of [predicate] objects, `lower < x < upper` for each feature, so
#' that it can be applied to any data set with [satisfies()], [coverage()] and
#' [precision()], or with [evaluate_anchor()].
#'
#' @inheritParams anchor_table
#' @param restricted_only Logical. If `TRUE`, features that the anchor does
#'   not restrict (it spans the whole neighbourhood along them) are left out
#'   of the rule, so the rule no longer confines them to the neighbourhood.
#'
#' @return An [anchors] object when one anchor is selected, otherwise a list
#'   of them named by anchor id.
#' @seealso [evaluate_anchor()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4
#' )
#' rule <- as_rule(result)
#' coverage(rule, dataset)
#' @export
as_rule <- function(result, id = NULL, cols = NULL, restricted_only = FALSE) {
  check_result(result)
  ids <- resolve_ids(result, id)
  rules <- lapply(ids, function(i) {
    tbl <- anchor_table(result, i, cols)
    if (restricted_only) {
      tbl <- tbl[tbl$restricted, ]
    }
    if (nrow(tbl) == 0) {
      cli::cli_abort(c(
        "Anchor {.val {i}} restricts none of the selected features",
        "i" = "Use {.code restricted_only = FALSE} to keep the neighbourhood bounds"
      ))
    }
    preds <- lapply(seq_len(nrow(tbl)), function(k) {
      list(
        predicate(feature = tbl$feature[k], operator = `>`, constant = tbl$lower[k]),
        predicate(feature = tbl$feature[k], operator = `<`, constant = tbl$upper[k])
      )
    })
    anchors(predicates = unlist(preds, recursive = FALSE))
  })
  if (length(ids) == 1) {
    return(rules[[1]])
  }
  stats::setNames(rules, as.character(ids))
}

#' Evaluate anchors on a data set
#'
#' @description
#' The precision and coverage that [make_anchors()] reports are computed on
#' the perturbation grid. `evaluate_anchor()` computes them on any other data
#' set, such as the training data, to check how the rule holds up beyond the
#' neighbourhood it was found in.
#'
#' @inheritParams as_rule
#' @param data A data frame with the anchor's features.
#' @param model_func The model's predict function, as passed to
#'   [make_anchors()].
#'
#' @return A tibble with one row per anchor: its `id`, the `target` class
#'   predicted at the instance, the number of rows of `data` (`n`), the number
#'   the rule covers (`n_covered`), the `coverage` (`n_covered / n`) and the
#'   `precision`, the share of covered rows that the model predicts as the
#'   target class (`NA` when the rule covers no rows).
#' @seealso [as_rule()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1:2, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4
#' )
#' evaluate_anchor(result, dataset, model_func)
#' @export
evaluate_anchor <- function(
  result,
  data,
  model_func,
  id = NULL,
  restricted_only = FALSE
) {
  check_result(result)
  cols <- anchor_features(result)
  purrr::map_dfr(resolve_ids(result, id), function(i) {
    rule <- as_rule(result, i, restricted_only = restricted_only)
    target <- anchor_target(result, i)
    if (length(target) != 1) {
      inst <- result$instance[result$instance$id == i, cols, drop = FALSE]
      target <- as.character(model_func(as.data.frame(inst)))
    }
    inside <- satisfies(rule, data)
    n_covered <- sum(inside)
    prec <- NA_real_
    if (n_covered > 0) {
      preds <- model_func(data[inside, , drop = FALSE])
      prec <- mean(as.character(preds) == target)
    }
    tibble::tibble(
      id = i,
      target = target,
      n = nrow(data),
      n_covered = n_covered,
      coverage = n_covered / nrow(data),
      precision = prec
    )
  })
}

#' Candidate cutpoints of each anchor
#'
#' @description
#' Each bound of an anchor is picked from a set of candidate cutpoints: the
#' quantiles of the perturbation grid below the instance (for the lower bound)
#' or above it (for the upper bound). Before the search, pruning drops
#' cutpoints that can never give the best box. `anchor_cutpoints()` lists all
#' candidates and whether pruning kept them.
#'
#' @inheritParams anchor_table
#'
#' @return A tibble with one row per candidate cutpoint: the anchor `id`, the
#'   `feature`, the `side` (`"lower"` or `"upper"`), its `rank` counted
#'   outward from the instance (1 is the closest), its `value`, whether it was
#'   `kept` by pruning, and its `index` among the kept cutpoints of that bound
#'   (`NA` when dropped). The `node_tag` of the reward history is made of these
#'   indices.
#' @seealso [anchor_history()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 8
#' )
#' anchor_cutpoints(result)
#' @export
anchor_cutpoints <- function(result, id = NULL) {
  check_result(result)
  check_stored(result, "cutpoints", "anchor_cutpoints")
  ids <- resolve_ids(result, id)
  result$cutpoints[result$cutpoints$id %in% ids, ]
}

#' Every box scored by the search, with its bounds
#'
#' @description
#' The `reward_history` element of a [make_anchors()] result identifies each
#' box by a `node_tag` of cutpoint indices. `anchor_history()` decodes the
#' tags into the bounds of each box, so that any box the search scored can be
#' drawn or turned into a rule.
#'
#' @inheritParams anchor_table
#'
#' @return The reward history as a tibble, with the anchor `id` first and,
#'   for each feature `x`, the columns `x_lower` and `x_upper` holding the
#'   bounds of the box. The column `chosen` is `TRUE` for the box returned as
#'   the anchor.
#' @seealso [anchor_cutpoints()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4
#' )
#' history <- anchor_history(result)
#' history[history$chosen, ]
#' @export
anchor_history <- function(result, id = NULL) {
  check_result(result)
  check_stored(result, "cutpoints", "anchor_history")
  cols <- anchor_features(result)
  purrr::map_dfr(resolve_ids(result, id), function(i) {
    h <- tibble::as_tibble(result$reward_history[result$reward_history$id == i, ])
    h <- dplyr::relocate(h, "id")
    cuts <- result$cutpoints[result$cutpoints$id == i & result$cutpoints$kept, ]
    idx <- matrix(
      as.integer(unlist(strsplit(h$node_tag, ":", fixed = TRUE))),
      ncol = 2 * length(cols),
      byrow = TRUE
    )
    b <- anchor_bounds(result, i, cols)
    chosen <- rep(TRUE, nrow(h))
    for (j in seq_along(cols)) {
      for (side in c("lower", "upper")) {
        k <- if (side == "lower") 2 * j - 1 else 2 * j
        sel <- cuts[cuts$feature == cols[j] & cuts$side == side, ]
        values <- sel$value[order(sel$index)]
        h[[paste0(cols[j], "_", side)]] <- values[idx[, k]]
        chosen <- chosen & values[idx[, k]] == b[[side]][[cols[j]]]
      }
    }
    h$chosen <- chosen
    h
  })
}

#' Build anchors over a grid of settings
#'
#' @description
#' The anchor depends on the radius, step and number of bins it is built
#' with. `anchor_sweep()` calls [make_anchors()] once for every row of `grid`
#' and gathers the results, to check how sensitive the anchor is to these
#' settings.
#'
#' @inheritParams make_anchors
#' @param grid A data frame whose columns are arguments of [make_anchors()],
#'   such as `perturb_distance`, `perturb_step`, `n_bins`, `search` or
#'   `prune`, with one row per combination to run; for example the result of
#'   `expand.grid()`.
#' @param ... Further arguments passed to every [make_anchors()] call. They
#'   cannot also be columns of `grid`.
#' @param keep_results Logical. Whether to keep each [make_anchors()] result
#'   in a list column `result`.
#'
#' @return A tibble with one row per setting and anchor: the columns of
#'   `grid`, then the columns of [summary()][summary.kultarr_anchors()] and a
#'   list column `bounds` holding the [anchor_table()] of the anchor.
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x + dataset$y > 1, "high", "low")
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#'
#' sweep <- anchor_sweep(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = data.frame(x = 0.6, y = 0.6),
#'   model_func = model_func,
#'   class_col = "cls",
#'   grid = expand.grid(perturb_distance = c(0.1, 0.2), n_bins = c(4, 8))
#' )
#' sweep[, c("perturb_distance", "n_bins", "prec", "cover")]
#' @export
anchor_sweep <- function(
  dataset,
  cols,
  instance,
  model_func,
  class_col,
  grid,
  ...,
  keep_results = FALSE
) {
  grid <- as.data.frame(grid, stringsAsFactors = FALSE)
  fixed <- c("dataset", "cols", "instance", "model_func", "class_col")
  allowed <- setdiff(names(formals(make_anchors)), fixed)
  bad <- setdiff(names(grid), allowed)
  if (length(bad) > 0) {
    cli::cli_abort(c(
      "{.arg grid} has column{?s} {.val {bad}} that {?is/are} not {?an argument/arguments} of {.fn make_anchors}",
      "i" = "Allowed columns are {.val {allowed}}"
    ))
  }
  dots <- list(...)
  clash <- intersect(names(dots), names(grid))
  if (length(clash) > 0) {
    cli::cli_abort("{.val {clash}} {?is/are} given both in {.arg grid} and in {.arg ...}")
  }
  rows <- lapply(seq_len(nrow(grid)), function(k) {
    setting <- lapply(as.list(grid[k, , drop = FALSE]), function(v) {
      if (is.factor(v)) as.character(v) else v
    })
    res <- rlang::exec(
      make_anchors,
      dataset = dataset,
      cols = cols,
      instance = instance,
      model_func = model_func,
      class_col = class_col,
      !!!setting,
      !!!dots
    )
    s <- summary(res)
    s$bounds <- lapply(s$id, function(i) {
      anchor_table(res, i) |> dplyr::select(-"id")
    })
    if (keep_results) {
      s$result <- rep(list(res), nrow(s))
    }
    dplyr::bind_cols(
      tibble::as_tibble(grid[rep(k, nrow(s)), , drop = FALSE]),
      s
    )
  })
  dplyr::bind_rows(rows)
}
