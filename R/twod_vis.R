#' Add rectangular layers from rule boundaries
#'
#' Converts a table of lower and upper boundaries into rectangular
#' `ggplot2` layers. Tables holding several anchors (with an `id` column) give
#' one rectangle per anchor.
#'
#' @param rule_tbl A data frame containing a `bound` column with `"lower"` and
#'   `"upper"` values and one column per feature, such as the `final_anchor` or
#'   `perturb_bounds` tables returned by [make_anchors()].
#' @param ... Additional arguments passed to [ggplot2::geom_rect()]. The
#'   rectangle has no fill by default so that points inside it stay visible.
#' @param cols The two feature columns to draw on the x and y axes. Can be
#'   omitted when `rule_tbl` has exactly two feature columns.
#'
#' @return A list containing a `ggplot2::geom_rect()` layer.
#'
#' @examples
#' rule_tbl <- tibble::tribble(
#'   ~bound,  ~x, ~y,
#'   "lower",  1,  2,
#'   "upper",  4,  6
#' )
#'
#' ggplot2::ggplot() +
#'   rule_rect_layers(
#'     rule_tbl,
#'     fill = "steelblue",
#'     alpha = 0.3
#'   )
#'
#' @importFrom rlang .data
#' @export
rule_rect_layers <- function(
  rule_tbl,
  ...,
  cols = NULL
) {
  features <- setdiff(colnames(rule_tbl), anchor_meta_cols)
  if (is.null(cols)) {
    if (length(features) != 2) {
      cli::cli_abort(c(
        "Supply the two columns to draw with {.arg cols}",
        "i" = "{.arg rule_tbl} has {length(features)} feature column{?s}: {.val {features}}"
      ))
    }
    cols <- features
  }
  if (length(cols) != 2) {
    cli::cli_abort("{.arg cols} must name exactly two columns")
  }

  if (!"id" %in% colnames(rule_tbl)) {
    rule_tbl$id <- 1
  }
  rect_data <- purrr::map_dfr(unique(rule_tbl$id), function(i) {
    b <- split_bounds(rule_tbl[rule_tbl$id == i, ], cols)
    tibble::tibble(
      id = i,
      xmin = b$lower[[1]],
      xmax = b$upper[[1]],
      ymin = b$lower[[2]],
      ymax = b$upper[[2]]
    )
  })

  rect_args <- utils::modifyList(
    list(fill = NA, colour = "black"),
    list(...)
  )
  list(
    do.call(
      ggplot2::geom_rect,
      c(
        list(
          data = rect_data,
          mapping = ggplot2::aes(
            xmin = .data$xmin,
            xmax = .data$xmax,
            ymin = .data$ymin,
            ymax = .data$ymax
          ),
          inherit.aes = FALSE
        ),
        rect_args
      )
    )
  )
}

#' Visualize anchors in the data space
#'
#' Draws each anchor together with the neighbourhood its perturbations were
#' drawn from. Perturbations are coloured by the model's prediction, and those
#' inside the anchor are drawn in full colour while those outside are faded, so
#' that the purity of the anchor (its precision) is visible.
#'
#' Classes are coloured with [kultarr_palette()], which stays readable with
#' the common colour vision deficiencies; with more than six classes a viridis
#' scale is used instead. Add another colour scale to the plot to change it.
#'
#' With two features the anchor is drawn as a rectangle in the original
#' coordinates. With more features the data and the anchor are first scaled so
#' that the neighbourhood is the unit hypercube, and then projected onto the
#' plane given by `basis`. The anchor becomes the projection of a
#' hyperrectangle and an axis glyph shows how each feature is oriented in the
#' view. Use [make_anchor_tour()] to look at the anchor from every direction.
#'
#' @param anchors The result of a `make_anchors()` call. A list of such results
#'   is also accepted, in which case the plots for all of them are returned.
#' @param dataset Optional. The dataset passed to `make_anchors()`, drawn in the
#'   background.
#' @param instance Optional. The points of interest, either as row numbers of
#'   `dataset` or as a data frame with one row per anchor. Only needed for
#'   results from older versions of `make_anchors()` that did not store the
#'   instance.
#' @param id Anchor ids to plot. Defaults to all anchors.
#' @param cols Feature columns to plot. Defaults to all features of the anchor.
#'   Pass two columns to draw the anchor in the plane of those features.
#' @param class_col Optional. Column of `dataset` used to colour its points.
#' @param basis How to choose the projection when there are more than two
#'   features: `"importance"` or `"guided"` (see [anchor_basis()]), or a
#'   `p x 2` matrix.
#' @param edges `"all"` to draw every edge of the anchor, or `"corner"` to only
#'   draw the edges meeting at the vertex closest to the point of interest,
#'   which keeps the plot readable for many features.
#' @param zoom Logical. Whether to limit the view to the neighbourhood.
#' @param max_points Maximum number of perturbations drawn per anchor.
#'
#' @return A named list of ggplot objects, one per anchor.
#' @importFrom rlang .data
#' @examples
#' set.seed(145)
#'
#' dataset <- data.frame(
#'   x = runif(50),
#'   y = runif(50)
#' )
#'
#' dataset$cls <- ifelse(
#'   dataset$x + dataset$y > 1,
#'   "positive",
#'   "negative"
#' )
#'
#' # A simple model function.
#' model_func <- function(data) {
#'   ifelse(data$x + data$y > 1, "positive", "negative")
#' }
#'
#' # Generate anchors for two observations.
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[c(1, 2), c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4,
#'   seed = 145
#' )
#'
#' # Visualise the resulting anchors.
#' plots <- vis_anchor(result, dataset = dataset, class_col = "cls")
#'
#' plots[[1]]
#' @export
vis_anchor <- function(
  anchors,
  dataset = NULL,
  instance = NULL,
  id = NULL,
  cols = NULL,
  class_col = NULL,
  basis = "importance",
  edges = c("all", "corner"),
  zoom = TRUE,
  max_points = 5000
) {
  edges <- match.arg(edges)
  if (!is_anchor_result(anchors)) {
    if (is.list(anchors) && all(vapply(anchors, is_anchor_result, logical(1)))) {
      plots <- lapply(anchors, function(result) {
        vis_anchor(
          result,
          dataset = dataset,
          instance = instance,
          id = id,
          cols = cols,
          class_col = class_col,
          basis = basis,
          edges = edges,
          zoom = zoom,
          max_points = max_points
        )
      })
      return(do.call(c, unname(plots)))
    }
    cli::cli_abort("{.arg anchors} must be the result of {.fn make_anchors}")
  }

  result <- anchors
  cols <- resolve_cols(result, cols)
  ids <- resolve_ids(result, id)
  if (length(cols) < 2) {
    cli::cli_abort("At least two features are needed to draw an anchor")
  }
  if (!is.null(class_col) && is.null(dataset)) {
    cli::cli_abort("{.arg class_col} needs {.arg dataset}")
  }
  instances <- resolve_instances(result, ids, cols, dataset, instance)

  plots <- lapply(seq_along(ids), function(k) {
    anchor_plot(
      result = result,
      id = ids[[k]],
      cols = cols,
      instance = instances[[k]],
      dataset = dataset,
      class_col = class_col,
      basis = basis,
      edges = edges,
      zoom = zoom,
      max_points = max_points
    )
  })
  names(plots) <- as.character(ids)
  plots
}

#' Find the point of interest for each anchor
#'
#' @return A list of named numeric vectors (or `NULL`), one per id.
#' @keywords internal
#' @noRd
resolve_instances <- function(result, ids, cols, dataset, instance) {
  if (is.null(instance)) {
    return(lapply(ids, function(i) anchor_bounds(result, i, cols)$instance))
  }
  if (is.numeric(instance) && is.null(dim(instance))) {
    if (is.null(dataset)) {
      cli::cli_abort("Row numbers in {.arg instance} need {.arg dataset}")
    }
    instance <- dataset[instance, , drop = FALSE]
  }
  instance <- as.data.frame(instance)
  if (nrow(instance) != length(ids)) {
    cli::cli_abort(c(
      "{.arg instance} must have one row per anchor",
      "i" = "Plotting {length(ids)} anchor{?s} but {.arg instance} has {nrow(instance)} row{?s}"
    ))
  }
  lapply(seq_len(nrow(instance)), function(k) unlist(instance[k, cols]))
}

#' Draw a single anchor
#' @keywords internal
#' @noRd
anchor_plot <- function(
  result,
  id,
  cols,
  instance,
  dataset,
  class_col,
  basis,
  edges,
  zoom,
  max_points
) {
  b <- anchor_bounds(result, id, cols)
  projected <- length(cols) > 2

  if (projected) {
    if (is.character(basis)) {
      basis <- anchor_basis(result, id, method = basis, cols = cols)
    }
    if (!is.matrix(basis) || !identical(dim(basis), c(length(cols), 2L))) {
      cli::cli_abort("{.arg basis} must be a {length(cols)} x 2 matrix")
    }
    to_view <- function(df) {
      scaled <- scale_to_bounds(df, b$nb_lower, b$nb_upper)
      P <- as.matrix(scaled[, cols]) %*% basis
      data.frame(P1 = P[, 1], P2 = P[, 2])
    }
    axis_labels <- c("P1", "P2")
  } else {
    to_view <- function(df) {
      df <- as.data.frame(df)
      data.frame(P1 = df[[cols[1]]], P2 = df[[cols[2]]])
    }
    axis_labels <- cols
  }

  perturbs <- anchor_perturbs(result, id)
  if (nrow(perturbs) > max_points) {
    perturbs <- perturbs[sort(sample.int(nrow(perturbs), max_points)), ]
  }
  perturb_view <- cbind(
    to_view(perturbs[, cols]),
    preds = perturbs$preds,
    contents = factor(
      ifelse(perturbs$inside, "inside", "outside"),
      levels = c("inside", "outside")
    )
  )
  perturb_view <- perturb_view[order(perturb_view$contents, decreasing = TRUE), ]

  box_segments <- function(lower, upper) {
    geom <- box_geometry(lower, upper, instance, edges)
    verts <- to_view(geom$points)
    data.frame(
      x = verts$P1[geom$edges[, 1]],
      y = verts$P2[geom$edges[, 1]],
      xend = verts$P1[geom$edges[, 2]],
      yend = verts$P2[geom$edges[, 2]]
    )
  }
  anchor_segs <- box_segments(b$lower, b$upper)
  nb_segs <- box_segments(b$nb_lower, b$nb_upper)
  nb_view <- to_view(box_geometry(b$nb_lower, b$nb_upper)$points)

  p <- ggplot2::ggplot()
  if (!is.null(dataset)) {
    data_view <- to_view(dataset[, cols])
    if (!is.null(class_col)) {
      data_view$cls <- dataset[[class_col]]
      p <- p +
        ggplot2::geom_point(
          data = data_view,
          ggplot2::aes(x = .data$P1, y = .data$P2, colour = .data$cls),
          shape = 1,
          alpha = 0.6
        )
    } else {
      p <- p +
        ggplot2::geom_point(
          data = data_view,
          ggplot2::aes(x = .data$P1, y = .data$P2),
          shape = 1,
          colour = "grey50",
          alpha = 0.6
        )
    }
  }

  p <- p +
    ggplot2::geom_point(
      data = perturb_view,
      ggplot2::aes(
        x = .data$P1,
        y = .data$P2,
        colour = .data$preds,
        alpha = .data$contents
      ),
      size = 0.6
    ) +
    ggplot2::scale_alpha_manual(
      values = c(inside = 0.9, outside = 0.15),
      name = "Perturbations",
      drop = FALSE
    ) +
    ggplot2::geom_segment(
      data = nb_segs,
      ggplot2::aes(x = .data$x, y = .data$y, xend = .data$xend, yend = .data$yend),
      colour = "grey40",
      linetype = "dashed"
    ) +
    ggplot2::geom_segment(
      data = anchor_segs,
      ggplot2::aes(x = .data$x, y = .data$y, xend = .data$xend, yend = .data$yend),
      colour = "black",
      linewidth = 0.7
    )

  if (!is.null(instance)) {
    p <- p +
      ggplot2::geom_point(
        data = to_view(as.data.frame(as.list(instance))),
        ggplot2::aes(x = .data$P1, y = .data$P2),
        shape = 21,
        size = 3.5,
        stroke = 1.2,
        colour = "black",
        fill = "white"
      )
  }

  if (projected) {
    p <- p + axes_glyph_layers(basis, nb_view$P1, nb_view$P2)
  }

  if (zoom) {
    pad <- 0.05
    xr <- range(nb_view$P1)
    yr <- range(nb_view$P2)
    p <- p +
      ggplot2::coord_cartesian(
        xlim = xr + c(-1, 1) * pad * diff(xr),
        ylim = yr + c(-1, 1) * pad * diff(yr)
      )
  }

  classes <- perturb_view$preds
  if (!is.null(dataset) && !is.null(class_col)) {
    classes <- c(as.character(classes), as.character(dataset[[class_col]]))
  }
  p +
    class_colour_scale(classes) +
    ggplot2::labs(
      title = paste("Anchor", id),
      subtitle = sprintf("Precision %.2f, coverage %.2f", b$prec, b$cover),
      x = axis_labels[1],
      y = axis_labels[2],
      colour = "Prediction"
    ) +
    ggplot2::theme_minimal()
}

#' Axis glyph showing where each feature points in a projection
#' @keywords internal
#' @noRd
axes_glyph_layers <- function(basis, P1, P2, length = 0.25) {
  span <- max(diff(range(P1)), diff(range(P2)))
  origin <- c(min(P1), min(P2)) + length * span * 0.6
  ax <- data.frame(
    feature = rownames(basis),
    x = origin[1],
    y = origin[2],
    xend = origin[1] + length * span * basis[, 1] * 0.5,
    yend = origin[2] + length * span * basis[, 2] * 0.5
  )
  # Features that point out of the screen would stack their labels on the origin
  ax <- ax[sqrt(rowSums(basis^2)) > 0.1, ]
  list(
    ggplot2::geom_segment(
      data = ax,
      ggplot2::aes(x = .data$x, y = .data$y, xend = .data$xend, yend = .data$yend),
      inherit.aes = FALSE,
      colour = "grey30",
      linewidth = 0.4
    ),
    ggplot2::geom_text(
      data = ax,
      ggplot2::aes(x = .data$xend, y = .data$yend, label = .data$feature),
      inherit.aes = FALSE,
      colour = "grey20",
      size = 3,
      vjust = -0.3
    )
  )
}
