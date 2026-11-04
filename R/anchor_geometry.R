#' Columns of `final_anchor` that are not features
#' @keywords internal
#' @noRd
anchor_meta_cols <- c("id", "bound", "reward", "prec", "cover")

#' Feature columns of a `make_anchors()` result
#' @keywords internal
#' @noRd
anchor_features <- function(result) {
  setdiff(colnames(result$final_anchor), anchor_meta_cols)
}

#' Check that an object looks like the result of `make_anchors()`
#' @keywords internal
#' @noRd
is_anchor_result <- function(x) {
  is.list(x) && all(c("final_anchor", "perturbs", "perturb_bounds") %in% names(x))
}

#' Resolve the anchor ids to use, defaulting to all of them
#' @keywords internal
#' @noRd
resolve_ids <- function(result, id = NULL) {
  ids <- unique(result$final_anchor$id)
  if (is.null(id)) {
    return(ids)
  }
  missing_ids <- setdiff(id, ids)
  if (length(missing_ids) > 0) {
    cli::cli_abort(c(
      "Unknown anchor id{?s}: {.val {missing_ids}}",
      "i" = "Available ids are {.val {ids}}"
    ))
  }
  id
}

#' Resolve the feature columns to use, defaulting to all of them
#' @keywords internal
#' @noRd
resolve_cols <- function(result, cols = NULL) {
  features <- anchor_features(result)
  if (is.null(cols)) {
    return(features)
  }
  missing_cols <- setdiff(cols, features)
  if (length(missing_cols) > 0) {
    cli::cli_abort(c(
      "Column{?s} {.val {missing_cols}} {?is/are} not part of the anchor",
      "i" = "The anchor was built on {.val {features}}"
    ))
  }
  cols
}

#' Turn a two row table of lower and upper bounds into named vectors
#' @keywords internal
#' @noRd
split_bounds <- function(bounds_tbl, cols) {
  bounds_tbl <- as.data.frame(bounds_tbl)
  if ("bound" %in% colnames(bounds_tbl)) {
    lower <- bounds_tbl[bounds_tbl$bound == "lower", cols, drop = FALSE]
    upper <- bounds_tbl[bounds_tbl$bound == "upper", cols, drop = FALSE]
  } else {
    lower <- bounds_tbl[1, cols, drop = FALSE]
    upper <- bounds_tbl[2, cols, drop = FALSE]
  }
  if (nrow(lower) != 1 || nrow(upper) != 1) {
    cli::cli_abort(c(
      "Expected exactly one lower and one upper bound",
      "i" = "Found {nrow(lower)} lower and {nrow(upper)} upper bound{?s}"
    ))
  }
  list(lower = unlist(lower), upper = unlist(upper))
}

#' Gather the geometry of a single anchor
#'
#' @return A list with the anchor bounds, the neighbourhood bounds, precision,
#'   coverage and the instance (or `NULL` when the result does not store it).
#' @keywords internal
#' @noRd
anchor_bounds <- function(result, id, cols = anchor_features(result)) {
  anchor_tbl <- result$final_anchor[result$final_anchor$id == id, ]
  nb_tbl <- result$perturb_bounds[result$perturb_bounds$id == id, ]
  anchor <- split_bounds(anchor_tbl, cols)
  nb <- split_bounds(nb_tbl, cols)
  instance <- NULL
  if (!is.null(result$instance)) {
    inst_row <- result$instance[result$instance$id == id, cols, drop = FALSE]
    if (nrow(inst_row) == 1) {
      instance <- unlist(inst_row)
    }
  }
  list(
    lower = anchor$lower,
    upper = anchor$upper,
    nb_lower = nb$lower,
    nb_upper = nb$upper,
    prec = anchor_tbl$prec[1],
    cover = anchor_tbl$cover[1],
    instance = instance
  )
}

#' Rescale columns so that the neighbourhood box becomes the unit hypercube
#'
#' Features where the neighbourhood has no width are mapped to 0.
#' @keywords internal
#' @noRd
scale_to_bounds <- function(data, lower, upper) {
  cols <- names(lower)
  width <- upper - lower
  width[width == 0] <- 1
  data <- as.data.frame(data)
  for (col in cols) {
    data[[col]] <- (data[[col]] - lower[[col]]) / width[[col]]
  }
  data
}

#' Vertices and edges of an axis parallel box
#'
#' The vertices follow the order of `geozoo::cube.iterate()`, which matches
#' `expand.grid()` on the lower and upper bounds.
#'
#' @param lower,upper Named numeric vectors of the box limits.
#' @param instance Named numeric vector of the point of interest, used to pick
#'   the corner when `edges = "corner"`.
#' @param edges `"all"` for all `p * 2^(p - 1)` edges, or `"corner"` for the
#'   `p` edges that meet at the vertex closest to `instance`.
#' @return A list with `points` (a data.frame of vertices) and `edges` (a two
#'   column matrix of 1-based row numbers of `points`).
#' @keywords internal
#' @noRd
box_geometry <- function(lower, upper, instance = NULL, edges = c("all", "corner")) {
  edges <- match.arg(edges)
  p <- length(lower)
  cube <- geozoo::cube.iterate(p = p)
  unit_points <- as.matrix(cube$points)
  points <- sweep(sweep(unit_points, 2, upper - lower, "*"), 2, lower, "+")
  colnames(points) <- names(lower)
  edge_mat <- unname(as.matrix(cube$edges))

  if (edges == "corner") {
    corner <- rep(0, p)
    if (!is.null(instance)) {
      corner <- as.numeric(instance[names(lower)] - lower > upper - instance[names(lower)])
    }
    corner_row <- which(apply(unit_points, 1, function(v) all(v == corner)))
    edge_mat <- edge_mat[edge_mat[, 1] == corner_row | edge_mat[, 2] == corner_row, , drop = FALSE]
    keep <- sort(unique(c(edge_mat)))
    edge_mat <- matrix(match(edge_mat, keep), ncol = 2)
    points <- points[keep, , drop = FALSE]
  }

  list(points = as.data.frame(points, row.names = NULL), edges = edge_mat)
}

#' Feature importance implied by anchors
#'
#' Compares the side lengths of each anchor with those of the neighbourhood
#' that its perturbations were drawn from. For feature \eqn{j} the importance
#' is \deqn{1 - \frac{A_{ju} - A_{jl}}{D_{ju} - D_{jl}}}{1 - (A_ju - A_jl) / (D_ju - D_jl)}
#' where \eqn{A} is the anchor, clipped to the neighbourhood, and \eqn{D} the
#' neighbourhood. A feature that
#' the anchor does not restrict scores 0, and a feature that the anchor
#' restricts to a narrow band scores close to 1.
#'
#' @param result The result of a `make_anchors()` call.
#' @param cols Feature columns to use. Defaults to all features of the anchor.
#'
#' @return A tibble with columns `id`, `feature` and `importance`. Features
#'   where the neighbourhood has no width get `NA`.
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
#' anchor_importance(result)
#' @export
anchor_importance <- function(result, cols = NULL) {
  cols <- resolve_cols(result, cols)
  purrr::map_dfr(resolve_ids(result), function(id) {
    b <- anchor_bounds(result, id, cols)
    nb_width <- b$nb_upper - b$nb_lower
    # Bin edges can lie just outside the neighbourhood, so the anchor is
    # clipped to it before comparing side lengths
    anchor_width <- pmin(b$upper, b$nb_upper) - pmax(b$lower, b$nb_lower)
    importance <- 1 - anchor_width / nb_width
    importance[nb_width == 0] <- NA_real_
    tibble::tibble(id = id, feature = cols, importance = unname(importance))
  })
}

#' Perturbations of an anchor marked by whether they fall inside it
#'
#' @param result The result of a `make_anchors()` call.
#' @param id Anchor ids to keep. Defaults to all anchors.
#'
#' @return The `perturbs` table of `result` with an added logical column
#'   `inside` that is `TRUE` for perturbations strictly inside the anchor. This
#'   is the rule `make_anchors()` uses for precision and coverage, so the share
#'   of perturbations inside equals the coverage of the anchor.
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
#' perturbs <- anchor_perturbs(result)
#' table(perturbs$inside, perturbs$preds)
#' @export
anchor_perturbs <- function(result, id = NULL) {
  cols <- anchor_features(result)
  purrr::map_dfr(resolve_ids(result, id), function(i) {
    b <- anchor_bounds(result, i, cols)
    perturbs <- result$perturbs[result$perturbs$id == i, ]
    inside <- rep(TRUE, nrow(perturbs))
    for (col in cols) {
      # make_anchors() counts a perturbation as covered only when it lies
      # strictly between the cutpoints, so the same rule is used here
      inside <- inside & perturbs[[col]] > b$lower[[col]] & perturbs[[col]] < b$upper[[col]]
    }
    perturbs$inside <- inside
    perturbs
  })
}

#' Choose a two dimensional projection to view an anchor
#'
#' The basis is expressed in the coordinates where the anchor's neighbourhood
#' is the unit hypercube, which is how [vis_anchor()] and [make_anchor_tour()]
#' scale the data. Use it as the start of a local tour with
#' `tourr::local_tour(anchor_basis(result, id))`.
#'
#' @param result The result of a `make_anchors()` call.
#' @param id The id of the anchor.
#' @param method `"importance"` uses the plane of the two features that the
#'   anchor restricts most (see [anchor_importance()]), where the anchor is drawn
#'   with its true side lengths. `"guided"` runs a guided tour with the LDA
#'   index on the model's predictions for the perturbations, which gives a view
#'   of the local decision boundary edge-on. Falls back to `"importance"` when
#'   the perturbations all have the same prediction.
#' @param cols Feature columns to use. Defaults to all features of the anchor.
#' @param max_points Maximum number of perturbations used by the guided tour.
#'
#' @return A `p x 2` orthonormal matrix with the feature names as row names.
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50), z = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y", "z"),
#'   instance = dataset[1, c("x", "y", "z")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4,
#'   perturb_step = 0.02
#' )
#' anchor_basis(result, id = 1)
#' @export
anchor_basis <- function(
  result,
  id,
  method = c("importance", "guided"),
  cols = NULL,
  max_points = 2000
) {
  method <- match.arg(method)
  cols <- resolve_cols(result, cols)
  id <- resolve_ids(result, id)[1]
  p <- length(cols)
  if (p < 2) {
    cli::cli_abort("At least two features are needed for a projection")
  }

  basis <- NULL
  if (method == "guided") {
    b <- anchor_bounds(result, id, cols)
    perturbs <- result$perturbs[result$perturbs$id == id, ]
    if (nrow(perturbs) > max_points) {
      perturbs <- perturbs[sort(sample.int(nrow(perturbs), max_points)), ]
    }
    cls <- droplevels(as.factor(perturbs$preds))
    if (nlevels(cls) < 2 || p == 2) {
      if (p > 2) {
        cli::cli_inform(
          "All perturbations have the same prediction, using the importance basis"
        )
      }
    } else {
      X <- as.matrix(scale_to_bounds(perturbs[, cols], b$nb_lower, b$nb_upper)[, cols])
      hist <- NULL
      utils::capture.output(
        hist <- suppressMessages(
          tourr::save_history(X, tourr::guided_tour(tourr::lda_pp(cls)), max_bases = 30)
        )
      )
      basis <- matrix(hist[, , dim(hist)[3]], ncol = 2)
    }
  }

  if (is.null(basis)) {
    importance <- anchor_importance(result, cols)
    importance <- importance$importance[importance$id == id]
    importance[is.na(importance)] <- -Inf
    top <- sort(order(importance, decreasing = TRUE)[1:2])
    basis <- matrix(0, nrow = p, ncol = 2)
    basis[top[1], 1] <- 1
    basis[top[2], 2] <- 1
  }

  dimnames(basis) <- list(cols, c("P1", "P2"))
  basis
}
