# Helpers ----------------------------------------------------------------------

#' Colours used by kultarr plots
#'
#' @description
#' `kultarr_palette()` returns the categorical colours used for predicted
#' classes in kultarr plots. They are taken from the Okabe-Ito palette and
#' ordered so that neighbouring colours stay distinct under the common forms
#' of colour blindness. `scale_colour_kultarr()` and `scale_fill_kultarr()`
#' apply them as discrete `ggplot2` scales.
#'
#' @param n Number of colours. At most 6; defaults to all of them.
#' @param ... Arguments passed to [ggplot2::scale_colour_manual()] or
#'   [ggplot2::scale_fill_manual()], such as `name` or `breaks`.
#'
#' @return `kultarr_palette()` returns a character vector of hex colours. The
#'   scale functions return a `ggplot2` scale.
#' @examples
#' kultarr_palette(2)
#'
#' df <- data.frame(x = 1:3, y = 1:3, cls = c("a", "b", "c"))
#' ggplot2::ggplot(df, ggplot2::aes(x, y, colour = cls)) +
#'   ggplot2::geom_point(size = 3) +
#'   scale_colour_kultarr()
#' @export
kultarr_palette <- function(n = NULL) {
  pal <- c("#0072B2", "#E69F00", "#009E73", "#D55E00", "#56B4E9", "#CC79A7")
  if (is.null(n)) {
    return(pal)
  }
  if (n > length(pal)) {
    cli::cli_abort(c(
      "kultarr has {length(pal)} class colours but {n} were requested",
      "i" = "Merge rare classes, or supply your own scale"
    ))
  }
  pal[seq_len(n)]
}

#' @rdname kultarr_palette
#' @export
scale_colour_kultarr <- function(...) {
  ggplot2::scale_colour_manual(values = kultarr_palette(), ...)
}

#' @rdname kultarr_palette
#' @export
scale_fill_kultarr <- function(...) {
  ggplot2::scale_fill_manual(values = kultarr_palette(), ...)
}

#' Colour scale for predicted classes
#'
#' Uses the kultarr palette for up to six classes and falls back to viridis,
#' which is also readable with colour vision deficiencies, for more.
#' @keywords internal
#' @noRd
class_colour_scale <- function(classes, ...) {
  n <- length(unique(as.character(classes)))
  if (n <= length(kultarr_palette())) {
    scale_colour_kultarr(...)
  } else {
    ggplot2::scale_colour_viridis_d(end = 0.9, ...)
  }
}

#' Pick exactly one anchor id
#' @keywords internal
#' @noRd
single_id <- function(result, id) {
  ids <- resolve_ids(result, id)
  if (length(ids) != 1) {
    cli::cli_abort(c(
      "Pick one anchor with {.arg id}",
      "i" = "The result holds {length(ids)} anchors: {.val {ids}}"
    ))
  }
  ids
}

#' Pick exactly two features to draw
#' @keywords internal
#' @noRd
two_cols <- function(result, cols) {
  cols <- resolve_cols(result, cols)
  if (length(cols) != 2) {
    cli::cli_abort(c(
      "This plot draws two features; pass them with {.arg cols}",
      "i" = "The anchor was built on {.val {cols}}"
    ))
  }
  cols
}

#' Layers that mark an anchor, its neighbourhood or its instance
#'
#' @description
#' These functions add parts of a [make_anchors()] result to a `ggplot2` plot
#' of two features:
#'
#' * `geom_anchor()` draws each anchor as a rectangle.
#' * `geom_neighbourhood()` draws the neighbourhood the anchor was searched in
#'   as a dashed rectangle.
#' * `geom_instance()` marks the explained instance with a black diamond.
#'
#' @inheritParams anchor_table
#' @param cols The two features on the x and y axes. Can be omitted when the
#'   anchor has exactly two features.
#' @param ... Arguments passed to [ggplot2::geom_rect()] (for
#'   `geom_anchor()` and `geom_neighbourhood()`) or [ggplot2::geom_point()]
#'   (for `geom_instance()`), overriding the defaults.
#'
#' @return A list of `ggplot2` layers.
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
#' ggplot2::ggplot(dataset, ggplot2::aes(x, y, colour = cls)) +
#'   ggplot2::geom_point() +
#'   geom_neighbourhood(result) +
#'   geom_anchor(result) +
#'   geom_instance(result, label = TRUE) +
#'   scale_colour_kultarr()
#' @name anchor_layers
NULL

#' @rdname anchor_layers
#' @export
geom_anchor <- function(result, id = NULL, cols = NULL, ...) {
  check_result(result)
  cols <- two_cols(result, cols)
  ids <- resolve_ids(result, id)
  rule_tbl <- result$final_anchor[result$final_anchor$id %in% ids, ]
  args <- utils::modifyList(list(linewidth = 1), list(...))
  do.call(rule_rect_layers, c(list(rule_tbl, cols = cols), args))
}

#' @rdname anchor_layers
#' @export
geom_neighbourhood <- function(result, id = NULL, cols = NULL, ...) {
  check_result(result)
  cols <- two_cols(result, cols)
  ids <- resolve_ids(result, id)
  nb_tbl <- result$perturb_bounds[result$perturb_bounds$id %in% ids, ]
  args <- utils::modifyList(
    list(colour = "grey30", linetype = "dashed", linewidth = 0.5),
    list(...)
  )
  do.call(rule_rect_layers, c(list(nb_tbl, cols = cols), args))
}

#' @rdname anchor_layers
#' @param size Size of the diamond.
#' @param label Logical. Whether to label the point \eqn{x_0}.
#' @export
geom_instance <- function(
  result,
  id = NULL,
  cols = NULL,
  size = 2.6,
  label = FALSE,
  ...
) {
  check_result(result)
  cols <- two_cols(result, cols)
  ids <- resolve_ids(result, id)
  inst <- as.data.frame(result$instance[result$instance$id %in% ids, ])
  pts <- data.frame(x = inst[[cols[1]]], y = inst[[cols[2]]])
  point_args <- utils::modifyList(
    list(
      data = pts,
      mapping = ggplot2::aes(x = .data$x, y = .data$y),
      inherit.aes = FALSE,
      shape = 23,
      size = size,
      fill = "black",
      colour = "white",
      stroke = 0.4
    ),
    list(...)
  )
  layers <- list(do.call(ggplot2::geom_point, point_args))
  if (label) {
    layers <- c(layers, list(ggplot2::geom_text(
      data = pts,
      mapping = ggplot2::aes(x = .data$x, y = .data$y),
      label = "x[0]",
      parse = TRUE,
      inherit.aes = FALSE,
      hjust = -0.4,
      vjust = -0.5,
      size = 3.5
    )))
  }
  layers
}

# Search diagnostics ------------------------------------------------------------

#' Plot every box the search scored
#'
#' @description
#' Plots the precision against the coverage of every box the search scored
#' for one anchor, coloured by reward, with lines of equal reward in the
#' background and the chosen anchor circled. The plot shows the trade-off the
#' search faced and how clearly the chosen box stands out.
#'
#' With `tau`, the region below precision `tau` is shaded and the box the
#' original anchors objective would choose (the widest box with precision at
#' least `tau`) is marked with a square.
#'
#' For anchors on two features a second panel draws the chosen box over the
#' perturbations. With `interactive = TRUE` the panels are linked, so
#' hovering over a point draws its box.
#'
#' @inheritParams anchor_table
#' @param id The anchor to plot. Can be omitted when the result holds one
#'   anchor.
#' @param tau Optional precision threshold of the original anchors objective.
#' @param contours Logical. Whether to draw lines of equal reward.
#' @param show_box Logical. Whether to add the panel with the chosen box. Only
#'   used for anchors on two features, and needs the \pkg{patchwork} package.
#' @param interactive Logical. Whether to link the panels with \pkg{ggiraph}.
#'
#' @return A ggplot, a \pkg{patchwork} of two ggplots when the box panel is
#'   shown, or a \pkg{ggiraph} widget when `interactive = TRUE`.
#' @seealso [anchor_history()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x + dataset$y > 1, "high", "low")
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = data.frame(x = 0.6, y = 0.6),
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 8
#' )
#' vis_history(result, tau = 0.95, show_box = FALSE)
#' @export
vis_history <- function(
  result,
  id = NULL,
  tau = NULL,
  contours = TRUE,
  show_box = TRUE,
  interactive = FALSE
) {
  check_result(result)
  id <- single_id(result, id)
  decoded <- !is.null(result$cutpoints)
  if (decoded) {
    hist <- anchor_history(result, id)
  } else {
    hist <- result$reward_history[result$reward_history$id == id, ]
    hist$chosen <- seq_len(nrow(hist)) == which.max(hist$reward)
  }
  cols <- anchor_features(result)
  show_box <- show_box && length(cols) == 2 && decoded
  if (show_box && !requireNamespace("patchwork", quietly = TRUE)) {
    cli::cli_warn("Install {.pkg patchwork} to show the box panel")
    show_box <- FALSE
  }
  if (interactive) {
    if (!show_box) {
      cli::cli_abort(c(
        "{.code interactive = TRUE} links the box panel, which needs",
        "*" = "an anchor on two features,",
        "*" = "a result from a kultarr version later than 2.0.0, and",
        "*" = "the {.pkg patchwork} package"
      ))
    }
    rlang::check_installed("ggiraph", "to link the panels")
  }

  hist <- hist[order(hist$reward), ]
  hist$tip <- sprintf(
    "precision %.3f<br>coverage %.3f<br>reward %.3f",
    hist$prec,
    hist$cover,
    hist$reward
  )
  if (decoded) {
    hist$tip <- paste0(
      vapply(seq_len(nrow(hist)), function(r) {
        paste(
          sprintf(
            "%s < %s < %s",
            fmt_num(unlist(hist[r, paste0(cols, "_lower")]), 3),
            cols,
            fmt_num(unlist(hist[r, paste0(cols, "_upper")]), 3)
          ),
          collapse = "<br>"
        )
      }, character(1)),
      "<br>",
      hist$tip
    )
  }

  chosen <- hist[hist$chosen, ][1, ]
  picks <- data.frame(cover = chosen$cover, prec = chosen$prec, who = "chosen anchor")
  if (!is.null(tau)) {
    feasible <- hist[hist$prec >= tau, ]
    if (nrow(feasible) > 0) {
      orig <- feasible[which.max(feasible$cover), ]
      picks <- rbind(picks, data.frame(
        cover = orig$cover,
        prec = orig$prec,
        who = "widest box above tau"
      ))
    }
  }

  p <- ggplot2::ggplot()
  if (!is.null(tau)) {
    p <- p +
      ggplot2::annotate(
        "rect",
        xmin = -Inf,
        xmax = Inf,
        ymin = -Inf,
        ymax = tau,
        fill = "grey92"
      ) +
      ggplot2::geom_hline(yintercept = tau, colour = "grey50", linewidth = 0.4)
  }
  if (contours) {
    grid <- expand.grid(
      cover = seq(0, max(hist$cover, 0.01), length.out = 120),
      prec = seq(min(hist$prec), 1, length.out = 120)
    )
    grid$reward <- (exp(grid$prec) + grid$prec * grid$cover) / 2
    p <- p +
      ggplot2::geom_contour(
        data = grid,
        ggplot2::aes(x = .data$cover, y = .data$prec, z = .data$reward),
        colour = "grey75",
        linewidth = 0.3,
        bins = 10
      )
  }
  point_mapping <- ggplot2::aes(
    x = .data$cover,
    y = .data$prec,
    colour = .data$reward
  )
  if (interactive) {
    point_mapping <- utils::modifyList(
      point_mapping,
      ggplot2::aes(data_id = .data$node_tag, tooltip = .data$tip)
    )
    p <- p +
      ggiraph::geom_point_interactive(
        data = hist,
        mapping = point_mapping,
        size = 0.9,
        alpha = 0.8
      )
  } else {
    p <- p +
      ggplot2::geom_point(data = hist, mapping = point_mapping, size = 0.9, alpha = 0.8)
  }
  p <- p +
    ggplot2::geom_point(
      data = picks,
      ggplot2::aes(x = .data$cover, y = .data$prec, shape = .data$who),
      size = 4.5,
      stroke = 1,
      colour = "black",
      fill = NA
    ) +
    ggplot2::scale_shape_manual(
      values = c(`chosen anchor` = 21, `widest box above tau` = 22),
      name = NULL
    ) +
    ggplot2::scale_colour_gradient(
      low = "#9ecae1",
      high = "#08306b",
      name = "Reward"
    ) +
    ggplot2::labs(
      x = "Coverage",
      y = "Precision",
      title = paste("Boxes scored for anchor", id),
      subtitle = sprintf("%s boxes", format(nrow(hist), big.mark = ","))
    ) +
    ggplot2::theme_minimal()

  if (!show_box) {
    return(p)
  }

  perturbs <- result$perturbs[result$perturbs$id == id, ]
  box <- ggplot2::ggplot() +
    ggplot2::geom_point(
      data = perturbs,
      ggplot2::aes(x = .data[[cols[1]]], y = .data[[cols[2]]], colour = .data$preds),
      size = 0.5,
      alpha = 0.6
    ) +
    geom_anchor(result, id = id) +
    geom_instance(result, id = id, size = 2.2) +
    class_colour_scale(perturbs$preds, name = "Prediction") +
    ggplot2::guides(colour = ggplot2::guide_legend(
      override.aes = list(size = 2, alpha = 1)
    )) +
    ggplot2::labs(x = cols[1], y = cols[2]) +
    ggplot2::theme_minimal()
  if (interactive) {
    box <- box +
      ggiraph::geom_rect_interactive(
        data = hist,
        ggplot2::aes(
          xmin = .data[[paste0(cols[1], "_lower")]],
          xmax = .data[[paste0(cols[1], "_upper")]],
          ymin = .data[[paste0(cols[2], "_lower")]],
          ymax = .data[[paste0(cols[2], "_upper")]],
          data_id = .data$node_tag
        ),
        fill = NA,
        colour = NA,
        linewidth = 1
      )
  }
  both <- patchwork::wrap_plots(p, box, nrow = 1)
  if (!interactive) {
    return(both)
  }
  ggiraph::girafe(
    ggobj = both,
    width_svg = 9,
    height_svg = 4.2,
    options = list(
      ggiraph::opts_hover(css = "stroke:#D55E00;stroke-width:2.5px;fill:none;"),
      ggiraph::opts_tooltip(
        css = "background:white;padding:4px;border:1px solid #999;font-size:11px;"
      ),
      ggiraph::opts_selection(type = "none"),
      ggiraph::opts_toolbar(saveaspng = FALSE)
    )
  )
}

#' Plot the candidate cutpoints of an anchor
#'
#' @description
#' Draws, for each feature, the candidate cutpoints the search could choose
#' the bounds of the anchor from. Lower-bound candidates lie below the
#' instance and upper-bound candidates above it; candidates dropped by pruning
#' are dotted, and the chosen bounds are marked with a triangle. The
#' background shows, for each slab between neighbouring cutpoints, the share
#' of perturbations in the slab on which the model agrees with its prediction
#' at the instance. Pruning drops the inner cutpoint of a slab where every
#' perturbation agrees and the outer cutpoint of a slab where none does.
#'
#' @inheritParams vis_history
#' @param cols Features to draw. Defaults to all features of the anchor.
#'
#' @return A ggplot with one panel per feature.
#' @seealso [anchor_cutpoints()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x + dataset$y > 1, "high", "low")
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = data.frame(x = 0.6, y = 0.6),
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 10
#' )
#' vis_cutpoints(result)
#' @export
vis_cutpoints <- function(result, id = NULL, cols = NULL) {
  check_result(result)
  id <- single_id(result, id)
  check_stored(result, "target", "vis_cutpoints")
  cols <- resolve_cols(result, cols)
  cp <- anchor_cutpoints(result, id)
  cp <- cp[cp$feature %in% cols, ]
  tbl <- anchor_table(result, id, cols)
  perturbs <- result$perturbs[result$perturbs$id == id, ]
  agree <- as.character(perturbs$preds) == anchor_target(result, id)

  slabs <- purrr::map_dfr(cols, function(col) {
    row <- tbl[tbl$feature == col, ]
    breaks <- sort(unique(c(
      cp$value[cp$feature == col],
      row$x0,
      row$nb_lower,
      row$nb_upper
    )))
    v <- perturbs[[col]]
    slab <- findInterval(v, breaks, rightmost.closed = TRUE)
    k <- seq_len(length(breaks) - 1)
    n <- tabulate(slab, nbins = length(breaks))[k]
    hits <- tabulate(slab[agree], nbins = length(breaks))[k]
    tibble::tibble(
      feature = col,
      xmin = breaks[k],
      xmax = breaks[k + 1],
      share = ifelse(n > 0, hits / n, NA_real_)
    )
  })
  cp$status <- factor(ifelse(cp$kept, "kept", "dropped"), c("kept", "dropped"))
  chosen <- tibble::tibble(
    feature = rep(tbl$feature, 2),
    side = rep(c("lower", "upper"), each = nrow(tbl)),
    value = c(tbl$lower, tbl$upper),
    mark = "chosen bound"
  )
  x0 <- tibble::tibble(feature = tbl$feature, value = tbl$x0)
  facet_levels <- function(d) {
    d$feature <- factor(d$feature, cols)
    d
  }

  ggplot2::ggplot() +
    ggplot2::geom_rect(
      data = facet_levels(slabs),
      ggplot2::aes(
        xmin = .data$xmin,
        xmax = .data$xmax,
        ymin = -0.5,
        ymax = 0.5,
        fill = .data$share
      )
    ) +
    ggplot2::geom_segment(
      data = facet_levels(cp),
      ggplot2::aes(
        x = .data$value,
        xend = .data$value,
        y = -0.5,
        yend = 0.5,
        colour = .data$side,
        linetype = .data$status
      ),
      linewidth = 0.8
    ) +
    ggplot2::geom_point(
      data = facet_levels(chosen),
      ggplot2::aes(x = .data$value, y = 0.68, shape = .data$mark),
      size = 2.6,
      fill = "black"
    ) +
    ggplot2::geom_point(
      data = facet_levels(x0),
      ggplot2::aes(x = .data$value, y = 0),
      shape = 23,
      size = 3,
      fill = "black",
      colour = "white",
      stroke = 0.4
    ) +
    ggplot2::facet_wrap(~feature, ncol = 1, scales = "free_x") +
    ggplot2::scale_fill_gradient(
      low = "#fafafa",
      high = "#8c8c8c",
      limits = c(0, 1),
      na.value = "white",
      name = "Share agreeing\nwith x0",
      guide = ggplot2::guide_colourbar(order = 4, barwidth = ggplot2::unit(8, "lines"))
    ) +
    ggplot2::scale_colour_manual(
      values = c(lower = kultarr_palette(1), upper = kultarr_palette(2)[2]),
      labels = c(lower = "candidate lower bound", upper = "candidate upper bound"),
      name = NULL,
      guide = ggplot2::guide_legend(order = 1)
    ) +
    ggplot2::scale_linetype_manual(
      values = c(kept = "solid", dropped = "dotted"),
      drop = FALSE,
      name = NULL,
      guide = ggplot2::guide_legend(order = 2)
    ) +
    ggplot2::scale_shape_manual(
      values = c(`chosen bound` = 25),
      name = NULL,
      guide = ggplot2::guide_legend(order = 3)
    ) +
    ggplot2::scale_y_continuous(limits = c(-0.5, 0.8), breaks = NULL) +
    ggplot2::labs(
      x = NULL,
      y = NULL,
      title = paste("Candidate cutpoints of anchor", id),
      subtitle = "Dotted cutpoints were dropped by pruning"
    ) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      panel.grid.minor = ggplot2::element_blank(),
      legend.position = "bottom",
      legend.box = "vertical",
      legend.spacing.y = ggplot2::unit(0, "lines"),
      legend.margin = ggplot2::margin(0, 0, 0, 0)
    )
}

# Anchors in data space --------------------------------------------------------

#' Check an anchor against a data set
#'
#' @description
#' Draws the anchor over the rows of `data`, coloured by the model's
#' prediction, with the neighbourhood the anchor was found in (dotted) and a
#' label giving the coverage and precision of the rule on `data` from
#' [evaluate_anchor()]. It shows whether the rule found on the perturbation
#' grid also holds for the data.
#'
#' With more than two features the plot shows the two in `cols`; the anchor
#' also restricts the other features, so points drawn inside the rectangle
#' are not necessarily covered by the rule. The label counts the rows the
#' rule actually covers.
#'
#' @inheritParams vis_history
#' @inheritParams evaluate_anchor
#' @inheritParams geom_anchor
#' @param underlay Optional list of `ggplot2` layers drawn below the points,
#'   such as the true class boundary.
#'
#' @return A ggplot.
#' @seealso [evaluate_anchor()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(200), y = runif(200))
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#' dataset$cls <- model_func(dataset)
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = data.frame(x = 0.6, y = 0.6),
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 8
#' )
#' vis_rule_check(result, dataset, model_func)
#' @export
vis_rule_check <- function(
  result,
  data,
  model_func,
  id = NULL,
  cols = NULL,
  underlay = NULL
) {
  check_result(result)
  id <- single_id(result, id)
  cols <- two_cols(result, cols)
  ev <- evaluate_anchor(result, data, model_func, id = id)
  pts <- data.frame(x = data[[cols[1]]], y = data[[cols[2]]], pred = model_func(data))
  label <- sprintf(
    "On %s rows\ncoverage %.1f%%\nprecision (class %s) %s",
    format(ev$n, big.mark = ","),
    100 * ev$coverage,
    ev$target,
    if (is.na(ev$precision)) "NA" else sprintf("%.2f", ev$precision)
  )
  ggplot2::ggplot() +
    underlay +
    ggplot2::geom_point(
      data = pts,
      ggplot2::aes(x = .data$x, y = .data$y, colour = .data$pred),
      size = 0.7,
      alpha = 0.6
    ) +
    geom_neighbourhood(result, id = id, cols = cols, linetype = "dotted") +
    geom_anchor(result, id = id, cols = cols, linewidth = 1.1) +
    geom_instance(result, id = id, cols = cols) +
    ggplot2::annotate(
      "label",
      x = -Inf,
      y = Inf,
      hjust = 0,
      vjust = 1,
      size = 3.2,
      label = label,
      fill = "white",
      alpha = 0.9
    ) +
    class_colour_scale(pts$pred, name = "Prediction") +
    ggplot2::guides(colour = ggplot2::guide_legend(
      override.aes = list(size = 2, alpha = 1)
    )) +
    ggplot2::labs(x = cols[1], y = cols[2]) +
    ggplot2::theme_minimal()
}

#' Scatterplot matrix of an anchor
#'
#' @description
#' Draws every pair of features in a scatterplot matrix, with the anchor
#' (black) and its neighbourhood (dashed) projected onto each pair and the
#' instance marked by a diamond. The diagonal shows the density of each
#' feature, by class when the points are coloured. It is the static
#' counterpart of [make_anchor_tour()] and works for any number of features.
#'
#' @inheritParams vis_history
#' @param dataset Optional. Data to draw. Defaults to the perturbations of the
#'   anchor, coloured by the model's prediction.
#' @param class_col Optional. Column of `dataset` to colour the points by.
#' @param cols Features to draw. Defaults to all features of the anchor.
#' @param density Logical. Whether to draw densities on the diagonal.
#' @param scales `"free"` gives each feature its own range; `"fixed"` uses
#'   one range for all, so that `ggplot2::coord_equal()` can be added.
#' @param labeller Passed to [ggplot2::facet_grid()].
#' @param max_points Maximum number of points drawn in each panel. Points
#'   inside the anchor are always kept.
#' @param highlight Logical. Whether to pick out the points that satisfy every
#'   condition of the anchor, on all of its features and not only the pair in
#'   the panel. These are drawn larger and on top, and the other points are
#'   faded, so the anchor shows as the same set of points in every panel.
#'
#' @return A ggplot.
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(200), y = runif(200), z = runif(200))
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#' dataset$cls <- model_func(dataset)
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y", "z"),
#'   instance = data.frame(x = 0.6, y = 0.6, z = 0.5),
#'   model_func = model_func,
#'   class_col = "cls",
#'   perturb_step = 0.04,
#'   n_bins = 6
#' )
#' vis_anchor_pairs(result, dataset = dataset, class_col = "cls")
#' @export
vis_anchor_pairs <- function(
  result,
  id = NULL,
  dataset = NULL,
  class_col = NULL,
  cols = NULL,
  density = TRUE,
  scales = c("free", "fixed"),
  labeller = "label_value",
  max_points = 5000,
  highlight = FALSE
) {
  check_result(result)
  scales <- match.arg(scales)
  id <- single_id(result, id)
  cols <- resolve_cols(result, cols)
  if (length(cols) < 2) {
    cli::cli_abort("At least two features are needed for a scatterplot matrix")
  }
  tbl <- anchor_table(result, id, cols)
  if (is.null(dataset)) {
    pts <- as.data.frame(result$perturbs[result$perturbs$id == id, ])
    group <- pts$preds
    group_name <- "Prediction"
  } else {
    pts <- as.data.frame(dataset)
    group <- if (is.null(class_col)) NULL else pts[[class_col]]
    group_name <- class_col
  }
  # Whether each point satisfies the anchor on all of its features
  tbl_all <- anchor_table(result, id)
  inside <- rep(TRUE, nrow(pts))
  for (k in seq_len(nrow(tbl_all))) {
    z <- pts[[tbl_all$feature[k]]]
    inside <- inside & z > tbl_all$lower[k] & z < tbl_all$upper[k]
  }
  if (nrow(pts) > max_points) {
    if (highlight) {
      n_out <- max(max_points - sum(inside), 0)
      out <- which(!inside)
      keep <- sort(c(which(inside), out[sample.int(length(out), min(n_out, length(out)))]))
    } else {
      keep <- sort(sample.int(nrow(pts), max_points))
    }
    pts <- pts[keep, , drop = FALSE]
    group <- group[keep]
    inside <- inside[keep]
  }
  grp <- if (is.null(group)) rep("all", nrow(pts)) else as.character(group)

  pairs <- expand.grid(xv = cols, yv = cols, stringsAsFactors = FALSE)
  off <- pairs[pairs$xv != pairs$yv, ]
  lookup <- function(v, col) stats::setNames(tbl[[col]], tbl$feature)[v]
  points_long <- purrr::map_dfr(seq_len(nrow(off)), function(i) {
    tibble::tibble(
      xv = off$xv[i],
      yv = off$yv[i],
      x = pts[[off$xv[i]]],
      y = pts[[off$yv[i]]],
      group = grp,
      inside = inside
    )
  })
  rect_of <- function(lo, hi) {
    tibble::tibble(
      xv = off$xv,
      yv = off$yv,
      xmin = lookup(off$xv, lo),
      xmax = lookup(off$xv, hi),
      ymin = lookup(off$yv, lo),
      ymax = lookup(off$yv, hi)
    )
  }
  anchor_rect <- rect_of("lower", "upper")
  nb_rect <- rect_of("nb_lower", "nb_upper")
  # The anchor can extend just past the neighbourhood, so it is clipped for
  # drawing; the neighbourhood is drawn separately
  anchor_rect$xmin <- pmax(anchor_rect$xmin, nb_rect$xmin)
  anchor_rect$xmax <- pmin(anchor_rect$xmax, nb_rect$xmax)
  anchor_rect$ymin <- pmax(anchor_rect$ymin, nb_rect$ymin)
  anchor_rect$ymax <- pmin(anchor_rect$ymax, nb_rect$ymax)
  x0 <- tibble::tibble(
    xv = off$xv,
    yv = off$yv,
    x = lookup(off$xv, "x0"),
    y = lookup(off$yv, "x0")
  )

  layer_data <- function(d) {
    d$xv <- factor(d$xv, cols)
    d$yv <- factor(d$yv, cols)
    d
  }
  p <- ggplot2::ggplot()
  point_mapping <- ggplot2::aes(x = .data$x, y = .data$y)
  if (!is.null(group)) {
    point_mapping <- utils::modifyList(point_mapping, ggplot2::aes(colour = .data$group))
  }
  point_args <- list(
    data = layer_data(if (highlight) points_long[!points_long$inside, ] else points_long),
    mapping = point_mapping,
    size = 0.3,
    alpha = if (highlight) 0.12 else 0.35
  )
  if (is.null(group)) {
    point_args$colour <- "grey40"
  }
  p <- p + do.call(ggplot2::geom_point, point_args)
  if (highlight && any(points_long$inside)) {
    in_args <- point_args
    in_args$data <- layer_data(points_long[points_long$inside, ])
    in_args$size <- 0.9
    in_args$alpha <- 0.9
    p <- p + do.call(ggplot2::geom_point, in_args)
  }

  if (density) {
    rng <- lapply(stats::setNames(cols, cols), function(v) {
      range(c(pts[[v]], lookup(v, "nb_lower"), lookup(v, "nb_upper")), na.rm = TRUE)
    })
    dens <- purrr::map_dfr(cols, function(v) {
      purrr::map_dfr(unique(grp), function(g) {
        vals <- pts[[v]][grp == g]
        if (length(vals) < 2) {
          return(NULL)
        }
        d <- stats::density(vals, from = rng[[v]][1], to = rng[[v]][2])
        tibble::tibble(xv = v, yv = v, x = d$x, dy = d$y, group = g)
      })
    })
    dens <- dens |>
      dplyr::group_by(.data$xv) |>
      dplyr::mutate(y = {
        r <- rng[[dplyr::first(.data$xv)]]
        r[1] + 0.9 * diff(r) * .data$dy / max(.data$dy)
      }) |>
      dplyr::ungroup()
    dens_mapping <- ggplot2::aes(x = .data$x, y = .data$y)
    if (!is.null(group)) {
      dens_mapping <- utils::modifyList(dens_mapping, ggplot2::aes(colour = .data$group))
    }
    line_args <- list(data = layer_data(dens), mapping = dens_mapping, linewidth = 0.7)
    if (is.null(group)) {
      line_args$colour <- "grey30"
    }
    p <- p + do.call(ggplot2::geom_line, line_args)
  }

  rect_mapping <- ggplot2::aes(
    xmin = .data$xmin,
    xmax = .data$xmax,
    ymin = .data$ymin,
    ymax = .data$ymax
  )
  p <- p +
    ggplot2::geom_rect(
      data = layer_data(nb_rect),
      mapping = rect_mapping,
      fill = NA,
      colour = "grey20",
      linetype = "dashed",
      linewidth = 0.4
    ) +
    ggplot2::geom_rect(
      data = layer_data(anchor_rect),
      mapping = rect_mapping,
      fill = NA,
      colour = "black",
      linewidth = 0.8
    ) +
    ggplot2::geom_point(
      data = layer_data(x0),
      ggplot2::aes(x = .data$x, y = .data$y),
      shape = 23,
      size = 1.8,
      fill = "black",
      colour = "white",
      stroke = 0.3
    ) +
    ggplot2::facet_grid(
      yv ~ xv,
      scales = scales,
      switch = "both",
      labeller = labeller
    ) +
    ggplot2::scale_x_continuous(n.breaks = 3) +
    ggplot2::scale_y_continuous(n.breaks = 3) +
    ggplot2::labs(x = NULL, y = NULL, colour = group_name) +
    ggplot2::theme_minimal() +
    ggplot2::theme(
      legend.position = "bottom",
      panel.grid = ggplot2::element_blank(),
      panel.border = ggplot2::element_rect(fill = NA, colour = "grey70"),
      strip.placement = "outside",
      panel.spacing = ggplot2::unit(0.8, "lines")
    )
  if (!is.null(group)) {
    p <- p +
      class_colour_scale(grp) +
      ggplot2::guides(colour = ggplot2::guide_legend(
        override.aes = list(size = 2, alpha = 1, linewidth = 0)
      ))
  }
  p
}

# Summaries -------------------------------------------------------------------

#' Plot anchor-based importances
#'
#' @description
#' Draws the importances of [anchor_importance()]. For one anchor the
#' importances are bars; for several anchors they form a heatmap with one row
#' per anchor and one column per feature.
#'
#' @inheritParams anchor_table
#' @param labels Logical. Whether to print the values. For heatmaps they are
#'   only printed when there are at most 200 cells.
#'
#' @return A ggplot.
#' @seealso [anchor_importance()], [anchor_table()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' dataset$cls <- ifelse(dataset$x > 0.5, "right", "left")
#' model_func <- function(data) ifelse(data$x > 0.5, "right", "left")
#'
#' result <- make_anchors(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = dataset[1:3, c("x", "y")],
#'   model_func = model_func,
#'   class_col = "cls",
#'   n_bins = 4
#' )
#' vis_importance(result, id = 1)
#' vis_importance(result)
#' @export
vis_importance <- function(result, id = NULL, cols = NULL, labels = TRUE) {
  check_result(result)
  cols <- resolve_cols(result, cols)
  tbl <- anchor_table(result, id, cols)
  tbl$feature <- factor(tbl$feature, cols)
  ids <- unique(tbl$id)
  if (length(ids) == 1) {
    p <- ggplot2::ggplot(tbl, ggplot2::aes(x = .data$importance, y = .data$feature)) +
      ggplot2::geom_col(fill = kultarr_palette(1), width = 0.6) +
      ggplot2::scale_y_discrete(limits = rev) +
      ggplot2::scale_x_continuous(limits = c(0, 1.08), breaks = seq(0, 1, 0.25)) +
      ggplot2::labs(
        x = "Importance",
        y = NULL,
        title = paste("Anchor-based importance, anchor", ids)
      ) +
      ggplot2::theme_minimal() +
      ggplot2::theme(panel.grid.major.y = ggplot2::element_blank())
    if (labels) {
      p <- p +
        ggplot2::geom_text(
          ggplot2::aes(label = sprintf("%.2f", .data$importance)),
          hjust = -0.2,
          size = 3.2,
          colour = "grey20"
        )
    }
    return(p)
  }
  tbl$anchor <- factor(tbl$id, rev(ids))
  p <- ggplot2::ggplot(tbl, ggplot2::aes(x = .data$feature, y = .data$anchor)) +
    ggplot2::geom_tile(ggplot2::aes(fill = .data$importance), colour = "white", linewidth = 0.8) +
    ggplot2::scale_fill_gradient(
      low = "#eef4fa",
      high = "#08306b",
      limits = c(0, 1),
      name = "Importance"
    ) +
    ggplot2::labs(x = NULL, y = "Anchor") +
    ggplot2::theme_minimal() +
    ggplot2::theme(panel.grid = ggplot2::element_blank())
  if (labels && nrow(tbl) <= 200) {
    p <- p +
      ggplot2::geom_text(
        ggplot2::aes(
          label = sprintf("%.2f", .data$importance),
          colour = .data$importance > 0.55
        ),
        size = 3,
        show.legend = FALSE
      ) +
      ggplot2::scale_colour_manual(values = c(`TRUE` = "white", `FALSE` = "grey20"))
  }
  p
}

#' Plot anchors built over a grid of settings
#'
#' @description
#' Draws the anchors of an [anchor_sweep()] in a grid of panels, one per
#' setting, with the neighbourhood (dashed), the instance and a label giving
#' the precision and coverage of the anchor and the number of boxes scored.
#'
#' @param sweep The result of [anchor_sweep()].
#' @param x,y The columns of the sweep's `grid` that vary across the columns
#'   and rows of panels.
#' @param id The anchor to draw. Can be omitted when the sweep explains one
#'   instance.
#' @param cols The two features to draw. Can be omitted when the anchors have
#'   exactly two features.
#' @param labeller Passed to [ggplot2::facet_grid()], for example
#'   `ggplot2::labeller(n_bins = function(b) paste(b, "bins"))`.
#' @inheritParams vis_rule_check
#'
#' @return A ggplot.
#' @seealso [anchor_sweep()]
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50))
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#' dataset$cls <- model_func(dataset)
#'
#' sweep <- anchor_sweep(
#'   dataset = dataset,
#'   cols = c("x", "y"),
#'   instance = data.frame(x = 0.6, y = 0.6),
#'   model_func = model_func,
#'   class_col = "cls",
#'   grid = expand.grid(perturb_distance = c(0.1, 0.2), n_bins = c(4, 8))
#' )
#' vis_sweep(sweep)
#' @export
vis_sweep <- function(
  sweep,
  x = "n_bins",
  y = "perturb_distance",
  id = NULL,
  cols = NULL,
  underlay = NULL,
  labeller = "label_both"
) {
  if (!is.data.frame(sweep) || !"bounds" %in% names(sweep)) {
    cli::cli_abort("{.arg sweep} must be the result of {.fn anchor_sweep}")
  }
  for (v in c(x, y)) {
    if (!v %in% names(sweep)) {
      cli::cli_abort("{.val {v}} is not a column of {.arg sweep}")
    }
  }
  ids <- unique(sweep$id)
  if (is.null(id)) {
    if (length(ids) != 1) {
      cli::cli_abort(c(
        "Pick one anchor with {.arg id}",
        "i" = "The sweep explains {length(ids)} instances: {.val {ids}}"
      ))
    }
    id <- ids
  }
  sweep <- sweep[sweep$id == id, ]
  features <- unique(sweep$bounds[[1]]$feature)
  if (is.null(cols)) {
    if (length(features) != 2) {
      cli::cli_abort(c(
        "This plot draws two features; pass them with {.arg cols}",
        "i" = "The anchors were built on {.val {features}}"
      ))
    }
    cols <- features
  }
  rows <- purrr::map_dfr(seq_len(nrow(sweep)), function(k) {
    b <- sweep$bounds[[k]]
    get <- function(col, f) b[[col]][b$feature == f]
    tibble::tibble(
      .x = sweep[[x]][k],
      .y = sweep[[y]][k],
      xmin = get("lower", cols[1]),
      xmax = get("upper", cols[1]),
      ymin = get("lower", cols[2]),
      ymax = get("upper", cols[2]),
      nb_xmin = get("nb_lower", cols[1]),
      nb_xmax = get("nb_upper", cols[1]),
      nb_ymin = get("nb_lower", cols[2]),
      nb_ymax = get("nb_upper", cols[2]),
      x0 = get("x0", cols[1]),
      y0 = get("x0", cols[2]),
      label = sprintf(
        "prec %.3f\ncov %.2f\n%s boxes",
        sweep$prec[k],
        sweep$cover[k],
        format(sweep$n_boxes[k], big.mark = ",")
      )
    )
  })
  names(rows)[1:2] <- c(x, y)
  ggplot2::ggplot(rows) +
    underlay +
    ggplot2::geom_rect(
      ggplot2::aes(
        xmin = .data$nb_xmin,
        xmax = .data$nb_xmax,
        ymin = .data$nb_ymin,
        ymax = .data$nb_ymax
      ),
      fill = NA,
      colour = "grey20",
      linetype = "dashed"
    ) +
    ggplot2::geom_rect(
      ggplot2::aes(
        xmin = .data$xmin,
        xmax = .data$xmax,
        ymin = .data$ymin,
        ymax = .data$ymax
      ),
      fill = NA,
      colour = "black",
      linewidth = 1
    ) +
    ggplot2::geom_point(
      ggplot2::aes(x = .data$x0, y = .data$y0),
      shape = 23,
      size = 2,
      fill = "black",
      colour = "white",
      stroke = 0.4
    ) +
    ggplot2::geom_label(
      ggplot2::aes(x = -Inf, y = Inf, label = .data$label),
      hjust = 0,
      vjust = 1,
      size = 2.6,
      fill = "white",
      alpha = 0.85,
      lineheight = 0.9
    ) +
    ggplot2::facet_grid(
      stats::as.formula(paste0("`", y, "` ~ `", x, "`")),
      labeller = labeller
    ) +
    ggplot2::labs(x = cols[1], y = cols[2]) +
    ggplot2::theme_minimal() +
    ggplot2::theme(panel.grid = ggplot2::element_blank())
}
