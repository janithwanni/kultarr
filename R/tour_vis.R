#' Check that an aesthetic has length 1 or n
#' @keywords internal
#' @noRd
check_aes_length <- function(x, n, arg, n_desc = n) {
  if (!length(x) %in% c(1, n)) {
    cli::cli_abort(c(
      "{.arg {arg}} should be a vector of length 1 or {n_desc}",
      "i" = "There {?is/are} {length(x)} element{?s}"
    ))
  }
  if (length(x) == 1) {
    x <- rep(x, n)
  }
  x
}

#' S7 class to hold the bounding box created by `make_anchors`
#'
#' @param bounds_tbl Tibble containing one lower and one upper row (marked by a
#'   `bound` column) and a column for each of the p predictors, such as the
#'   `final_anchor` or `perturb_bounds` tables of a single anchor.
#' @param target_inst_row Tibble of one row and p columns for the target instance.
#' @param point_colors Character vector of 1 value or one value per vertex
#'   (`2^p` when `edges = "all"`, `p + 1` when `edges = "corner"`).
#' @param edges_colors Character vector of 1 value or one value per edge
#'   (`2^(p-1) * p` when `edges = "all"`, `p` when `edges = "corner"`).
#' @param edges `"all"` to draw every edge of the box, or `"corner"` to only
#'   draw the `p` edges that meet at the vertex closest to the target instance.
#'   A box has `p * 2^(p - 1)` edges, so `"corner"` keeps tours of many
#'   features readable.
#'
#' @return S7 object of class bounding box
#'
#' @examples
#' bounds <- data.frame(
#'   x = c(0.2, 0.6),
#'   y = c(0.1, 0.5),
#'   z = c(0.3, 0.9),
#'   bound = c("lower", "upper")
#' )
#' inst <- data.frame(x = 0.4, y = 0.3, z = 0.5)
#' box <- bounding_box(bounds, inst, point_colors = "red", edges_colors = "black")
#' box@box$points
#'
#' # Only the edges meeting at the vertex closest to the instance
#' bounding_box(bounds, inst, "red", "black", edges = "corner")
#'
#' # Several boxes can be held together
#' bounding_boxes(c(box, box))
#'
#' @rdname bounding_box
#' @export
bounding_box <- S7::new_class(
  "bounding_box",
  properties = list(
    raw_data = S7::class_data.frame,
    target_inst_row = S7::class_data.frame,
    box = S7::class_list,
    point_colors = S7::class_vector,
    edges_colors = S7::class_vector
  ),
  constructor = function(
    bounds_tbl,
    target_inst_row,
    point_colors,
    edges_colors,
    edges = c("all", "corner")
  ) {
    edges <- match.arg(edges)
    if ("id" %in% colnames(bounds_tbl) && length(unique(bounds_tbl$id)) > 1) {
      cli::cli_abort(c(
        "{.arg bounds_tbl} holds {length(unique(bounds_tbl$id))} anchors",
        "i" = "Filter it to a single {.field id}, or use {.fn make_anchor_tour}"
      ))
    }
    cols <- intersect(colnames(target_inst_row), colnames(bounds_tbl))
    if (length(cols) == 0) {
      cli::cli_abort(
        "{.arg bounds_tbl} and {.arg target_inst_row} have no columns in common"
      )
    }
    target_inst_row <- as.data.frame(target_inst_row)[, cols, drop = FALSE]
    bounds <- split_bounds(bounds_tbl, cols)
    cube <- box_geometry(
      bounds$lower,
      bounds$upper,
      instance = unlist(target_inst_row[1, ]),
      edges = edges
    )

    point_colors <- check_aes_length(
      point_colors,
      nrow(cube$points),
      "point_colors",
      if (edges == "all") "2^p" else "p + 1"
    )
    edges_colors <- check_aes_length(
      edges_colors,
      nrow(cube$edges),
      "edges_colors",
      if (edges == "all") "2^(p-1)*p" else "p"
    )

    S7::new_object(
      S7::S7_object(),
      raw_data = as.data.frame(bounds_tbl),
      target_inst_row = target_inst_row,
      box = cube,
      point_colors = point_colors,
      edges_colors = edges_colors
    )
  }
)

#' S7 class to hold a list of bounding boxes
#'
#' @param boxes A vector of S7 objects of class bounding box
#'
#' @return S7 object of class bounding boxes
#'
#' @rdname bounding_box
#' @export
bounding_boxes <- S7::new_class(
  "bounding_boxes",
  properties = list(
    boxes = S7::class_vector # a vector of bounding box class
  ),
  validator = function(self) {
    if (!all(sapply(self@boxes, \(x) S7::S7_inherits(x, bounding_box)))) {
      return(
        "The list of boxes should all inherit from the box class"
      )
    }
  }
)

#' Data structure to hold information necessary to animate tours
#'
#' The vertices of the boxes come first in `tour_vis_data$points`, followed
#' by the target instances of the boxes and then by `data`.
#'
#' @param b_boxes S7 object of type boundary boxes
#' @param data data.frame of points to visualize on tours. Only the columns of
#'   the boxes are used.
#' @param point_colors Character vector of one or nrow(data)
#' @param point_shapes Numeric vector of one or nrow(data) containing shape number. Defaults to hollow (i.e. 1)
#' @param point_sizes Numeric vector of one or nrow(data) containing size. Defaults to 1
#' @param show_instance Logical. Whether to draw the target instance of each
#'   box as a large point. Defaults to TRUE.
#' @param scale_bounds Optional list with named numeric vectors `lower` and
#'   `upper`. When given, `animate_anchor(rescale = TRUE)` maps this box to the
#'   unit hypercube instead of rescaling each column to its range.
#'
#' @return An S7 object of class `anchor_tour`, to pass to [animate_anchor()]
#'   or [explore_anchor()]. Its `tour_vis_data` property holds the `points`
#'   and `edges` to draw.
#'
#' @seealso [make_anchor_tour()] builds an `anchor_tour` directly from the
#'   result of [make_anchors()].
#'
#' @examples
#' set.seed(145)
#' data <- data.frame(x = runif(30), y = runif(30), z = runif(30))
#' bounds <- data.frame(
#'   x = c(0.2, 0.6),
#'   y = c(0.1, 0.5),
#'   z = c(0.3, 0.9),
#'   bound = c("lower", "upper")
#' )
#' box <- bounding_box(bounds, data[1, ], "red", "black")
#' tour <- anchor_tour(box, data, point_colors = "grey50")
#' head(tour@tour_vis_data$points)
#'
#' @export
anchor_tour <- S7::new_class(
  "anchor_tour",
  properties = list(
    raw_boxes = S7::new_union(bounding_box, bounding_boxes),
    raw_data = S7::class_data.frame,
    tour_vis_data = S7::class_list,
    tour_vis_colors = S7::class_vector,
    tour_edges_colors = S7::class_vector,
    tour_point_shapes = S7::class_vector,
    tour_point_sizes = S7::class_vector,
    box_indices = S7::class_vector,
    instance_indices = S7::class_vector,
    scale_bounds = S7::class_list
  ),
  constructor = function(
    b_boxes,
    data,
    point_colors,
    point_shapes = 1,
    point_sizes = 1,
    show_instance = TRUE,
    scale_bounds = NULL
  ) {
    point_colors <- check_aes_length(point_colors, nrow(data), "point_colors", "nrow(data)")
    point_shapes <- check_aes_length(point_shapes, nrow(data), "point_shapes", "nrow(data)")
    point_sizes <- check_aes_length(point_sizes, nrow(data), "point_sizes", "nrow(data)")

    if (S7::S7_inherits(b_boxes, bounding_box)) {
      b_boxes <- bounding_boxes(c(b_boxes))
    }
    cols <- colnames(b_boxes@boxes[[1]]@box$points)
    missing_cols <- setdiff(cols, colnames(data))
    if (length(missing_cols) > 0) {
      cli::cli_abort("{.arg data} is missing column{?s} {.val {missing_cols}}")
    }

    tour_vis_points <- NULL # the bounding box points are added first
    tour_vis_edges <- NULL # the bounding box edges are added with edge counts
    tour_vis_colors <- NULL # the colors of the points including bounding boxes vertices used in the tourr visualization
    tour_edges_colors <- NULL # the colors of the edges of all bounding boxes
    tour_point_shapes <- NULL # the shape of the points in the entire tour
    tour_point_sizes <- NULL # the size of the points in the entire tour
    increment <- 0
    box_indices <- c() # the last row of each box in tour_vis_data$points
    for (b_box in b_boxes@boxes) {
      # The edges refer to rows of their own box, so they are shifted by
      # the number of vertices of all the boxes added before
      tour_vis_points <- rbind(tour_vis_points, b_box@box$points[, cols, drop = FALSE])
      tour_vis_edges <- rbind(tour_vis_edges, b_box@box$edges + increment)
      increment <- increment + nrow(b_box@box$points)
      box_indices <- c(box_indices, increment)

      tour_vis_colors <- c(tour_vis_colors, b_box@point_colors)
      tour_point_shapes <- c(
        tour_point_shapes,
        rep(16, length(b_box@point_colors))
      ) # for solids
      tour_point_sizes <- c(
        tour_point_sizes,
        rep(1, length(b_box@point_colors))
      ) # box edges are size 1
      tour_edges_colors <- c(tour_edges_colors, b_box@edges_colors)
    }

    instance_indices <- integer(0) # the rows of the target instances
    if (show_instance) {
      instances <- NULL
      instance_colors <- NULL
      for (b_box in b_boxes@boxes) {
        instances <- rbind(instances, b_box@target_inst_row[, cols, drop = FALSE])
        instance_colors <- c(instance_colors, b_box@edges_colors[1])
      }
      keep <- !duplicated(instances)
      instance_indices <- increment + seq_len(sum(keep))
      tour_vis_points <- rbind(tour_vis_points, instances[keep, , drop = FALSE])
      tour_vis_colors <- c(tour_vis_colors, instance_colors[keep])
      tour_point_shapes <- c(tour_point_shapes, rep(18, sum(keep)))
      tour_point_sizes <- c(tour_point_sizes, rep(2.5, sum(keep)))
    }

    tour_vis_points <- rbind(
      as.data.frame(tour_vis_points),
      as.data.frame(data)[, cols, drop = FALSE]
    )
    rownames(tour_vis_points) <- NULL
    tour_vis_colors <- c(tour_vis_colors, point_colors)
    tour_point_shapes <- c(tour_point_shapes, point_shapes)
    tour_point_sizes <- c(tour_point_sizes, point_sizes)

    if (is.null(scale_bounds)) {
      scale_bounds <- list()
    }

    if (length(cols) > 6 && nrow(tour_vis_edges) > 6 * 2^5 * length(b_boxes@boxes)) {
      cli::cli_warn(c(
        "Each box has {length(cols) * 2^(length(cols) - 1)} edges in {length(cols)} dimensions",
        "i" = "Use {.code edges = \"corner\"} or fewer features to keep the tour readable"
      ))
    }

    S7::new_object(
      S7::S7_object(),
      raw_boxes = b_boxes,
      raw_data = as.data.frame(data),
      tour_vis_data = list(
        points = tour_vis_points,
        edges = tour_vis_edges
      ),
      tour_vis_colors = tour_vis_colors,
      tour_edges_colors = tour_edges_colors,
      tour_point_shapes = tour_point_shapes,
      tour_point_sizes = tour_point_sizes,
      box_indices = box_indices,
      instance_indices = instance_indices,
      scale_bounds = scale_bounds
    )
  }
)

#' Build a tour of an anchor from the result of `make_anchors()`
#'
#' Collects everything needed to look at an anchor in a tour: the anchor box,
#' the neighbourhood box its perturbations were drawn from, the point of
#' interest and the perturbations themselves. Perturbations are coloured by the
#' model's prediction and are faded when they fall outside the anchor, so that
#' the purity of the anchor is visible in every frame.
#'
#' The tour is scaled so that the neighbourhood becomes the unit hypercube.
#' The side lengths of the anchor on screen are then directly comparable to
#' [anchor_importance()], and bases from [anchor_basis()] can be used as the
#' start of a local tour.
#'
#' @param result The result of a `make_anchors()` call.
#' @param id The id of the anchor to show.
#' @param cols Feature columns to tour. Defaults to all features of the anchor.
#'   Restricting the tour to the features the anchor restricts (those with a
#'   positive [anchor_importance()]) helps for many features.
#' @param dataset Optional. Data drawn as hollow grey points, such as the
#'   training data. Only the points inside the neighbourhood are drawn.
#' @param edges `"all"` or `"corner"`, see [bounding_box()].
#' @param max_points Maximum number of perturbations included in the tour.
#' @param palette Optional. Colours for the predicted classes, either unnamed
#'   or named by class.
#' @param anchor_color Colour of the anchor box and of the point of interest.
#' @param neighbourhood_color Colour of the neighbourhood box.
#' @param outside_alpha Opacity of the perturbations outside the anchor.
#'
#' @return An [anchor_tour] object to pass to [animate_anchor()] or
#'   [explore_anchor()].
#' @examples
#' set.seed(145)
#' dataset <- data.frame(x = runif(50), y = runif(50), z = runif(50))
#' dataset$cls <- ifelse(dataset$x + dataset$y > 1, "high", "low")
#' model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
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
#' tour <- make_anchor_tour(result, id = 1)
#' \donttest{
#' if (requireNamespace("gifski", quietly = TRUE)) {
#'   animate_anchor(
#'     tour,
#'     gif_file = tempfile(fileext = ".gif"),
#'     tour_path = tourr::local_tour(anchor_basis(result, 1, "guided")),
#'     frames = 20
#'   )
#' }
#' }
#' @export
make_anchor_tour <- function(
  result,
  id,
  cols = NULL,
  dataset = NULL,
  edges = c("all", "corner"),
  max_points = 2500,
  palette = NULL,
  anchor_color = "black",
  neighbourhood_color = "grey50",
  outside_alpha = 0.2
) {
  edges <- match.arg(edges)
  cols <- resolve_cols(result, cols)
  id <- resolve_ids(result, id)
  if (length(id) != 1) {
    cli::cli_abort("{.arg id} must be a single anchor id")
  }
  b <- anchor_bounds(result, id, cols)
  instance <- b$instance
  if (is.null(instance)) {
    cli::cli_abort(c(
      "The result does not store the point of interest",
      "i" = "Rerun {.fn make_anchors} with the current version of kultarr"
    ))
  }
  inst_row <- as.data.frame(as.list(instance))
  bounds_tbl <- function(lower, upper) {
    rbind(
      as.data.frame(as.list(lower)) |> dplyr::mutate(bound = "lower"),
      as.data.frame(as.list(upper)) |> dplyr::mutate(bound = "upper")
    )
  }
  boxes <- bounding_boxes(c(
    bounding_box(
      bounds_tbl(b$lower, b$upper),
      inst_row,
      point_colors = anchor_color,
      edges_colors = anchor_color,
      edges = edges
    ),
    bounding_box(
      bounds_tbl(b$nb_lower, b$nb_upper),
      inst_row,
      point_colors = neighbourhood_color,
      edges_colors = neighbourhood_color,
      edges = edges
    )
  ))

  perturbs <- anchor_perturbs(result, id)
  if (nrow(perturbs) > max_points) {
    perturbs <- perturbs[sort(sample.int(nrow(perturbs), max_points)), ]
  }
  preds <- as.factor(perturbs$preds)
  if (is.null(palette)) {
    palette <- grDevices::hcl.colors(max(nlevels(preds), 2), "Dark 3")
  }
  if (is.null(names(palette))) {
    palette <- stats::setNames(palette[seq_len(nlevels(preds))], levels(preds))
  }
  colors <- unname(palette[as.character(preds)])
  colors[!perturbs$inside] <- grDevices::adjustcolor(
    colors[!perturbs$inside],
    alpha.f = outside_alpha
  )
  data <- as.data.frame(perturbs)[, cols, drop = FALSE]
  shapes <- rep(16, nrow(data))
  sizes <- rep(0.6, nrow(data))

  if (!is.null(dataset)) {
    dataset <- as.data.frame(dataset)[, cols, drop = FALSE]
    in_nb <- rep(TRUE, nrow(dataset))
    for (col in cols) {
      in_nb <- in_nb & dataset[[col]] >= b$nb_lower[[col]] & dataset[[col]] <= b$nb_upper[[col]]
    }
    dataset <- dataset[in_nb, , drop = FALSE]
    data <- rbind(data, dataset)
    colors <- c(colors, rep("grey60", nrow(dataset)))
    shapes <- c(shapes, rep(1, nrow(dataset)))
    sizes <- c(sizes, rep(1, nrow(dataset)))
  }

  anchor_tour(
    boxes,
    data,
    point_colors = colors,
    point_shapes = shapes,
    point_sizes = sizes,
    scale_bounds = list(lower = b$nb_lower, upper = b$nb_upper)
  )
}

#' Points of a tour, rescaled as requested
#' @keywords internal
#' @noRd
tour_points <- function(x, rescale) {
  data <- x@tour_vis_data$points
  if (isTRUE(rescale)) {
    if (length(x@scale_bounds) > 0) {
      data <- scale_to_bounds(data, x@scale_bounds$lower, x@scale_bounds$upper)
    } else {
      data <- tourr::rescale(as.matrix(data))
    }
  }
  as.matrix(data)
}

#' @title Generic function to visualize tours
#'
#' @description
#' This function enables the user to animate the anchor in high dimensions using tourrs
#'
#' `r doclisting::methods_list("animate_anchor")`
#'
#' @param x An object of type anchor_tour
#' @param gif_file The file location to save the gif file
#' @param tour_path An object of type 'tour_path' from the tourr package.
#'   Defaults to grand_tour(). Use `tourr::local_tour(anchor_basis(...))` to
#'   rock around a view chosen for the anchor.
#' @param width the width of the gif file. Defaults to 500
#' @param height the height of the gif file. Defaults to 500
#' @param frames the number of frames to be included in the gif file. Defaults to 360
#' @param loop Logical. Defaults to TRUE
#' @param rescale Logical. whether to rescale the data or not. Defaults to TRUE.
#'   Tours made by [make_anchor_tour()] are scaled so that the neighbourhood is
#'   the unit hypercube, other tours rescale each column to its range.
#' @param display `"xy"` for a scatterplot of the projection, or `"slice"` to
#'   only highlight the points close to the projection plane through the point
#'   of interest of the first box (see [tourr::display_slice()]).
#' @param ... Additional arguments passed to [tourr::display_xy()] or
#'   [tourr::display_slice()]
#'
#' @return None. Saves GIF at file location
#' @rdname animate_anchor
#' @examples
#' \donttest{
#' # Animate the projection of an anchor tour, which needs the gifski package.
#' if (requireNamespace("gifski", quietly = TRUE)) {
#'   set.seed(145)
#'   dataset <- data.frame(x = runif(50), y = runif(50), z = runif(50))
#'   dataset$cls <- ifelse(dataset$x + dataset$y > 1, "high", "low")
#'   model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#'
#'   result <- make_anchors(
#'     dataset = dataset,
#'     cols = c("x", "y", "z"),
#'     instance = dataset[1, c("x", "y", "z")],
#'     model_func = model_func,
#'     class_col = "cls",
#'     n_bins = 4,
#'     perturb_step = 0.02
#'   )
#'   tour <- make_anchor_tour(result, id = 1)
#'
#'   animate_anchor(
#'     x = tour,
#'     gif_file = tempfile(fileext = ".gif"),
#'     frames = 20,
#'     width = 400,
#'     height = 400
#'   )
#' }
#' }
#' @export
animate_anchor <- S7::new_generic(
  name = "animate_anchor",
  dispatch_args = "x",
  function(
    x,
    gif_file,
    tour_path = tourr::grand_tour(),
    width = 500,
    height = 500,
    frames = 360,
    loop = TRUE,
    rescale = TRUE,
    display = c("xy", "slice"),
    ...
  ) {
    S7::S7_dispatch()
  }
)

#' @rdname animate_anchor
S7::method(animate_anchor, anchor_tour) <- function(
  x,
  gif_file,
  tour_path = tourr::grand_tour(),
  width = 500,
  height = 500,
  frames = 360,
  loop = TRUE,
  rescale = TRUE,
  display = c("xy", "slice"),
  ...
) {
  display <- match.arg(display)
  data <- tour_points(x, rescale)

  if (display == "slice") {
    # The anchor of the slice has to be in the same coordinates as the data,
    # so it is read back from the row where the instance was placed
    if (length(x@instance_indices) == 0) {
      cli::cli_abort(
        "A slice needs the target instance, create the tour with {.code show_instance = TRUE}"
      )
    }
    tour_display <- tourr::display_slice(
      col = x@tour_vis_colors,
      edges = x@tour_vis_data$edges,
      edges.col = x@tour_edges_colors,
      anchor = data[x@instance_indices[1], , drop = FALSE],
      ...
    )
  } else {
    tour_display <- tourr::display_xy(
      col = x@tour_vis_colors,
      edges = x@tour_vis_data$edges,
      edges.col = x@tour_edges_colors,
      pch = x@tour_point_shapes,
      cex = x@tour_point_sizes,
      ...
    )
  }

  tourr::render_gif(
    data = data,
    tour_path = tour_path,
    tour_display,
    gif_file = gif_file,
    loop = loop,
    width = width,
    height = height,
    frames = frames
  )
}

#' Explore an anchor interactively
#'
#' Shows an [anchor_tour] as an interactive `detourr` widget, where the tour
#' can be paused, rewound and the points hovered over.
#'
#' @param x An object of type anchor_tour, as made by [make_anchor_tour()].
#' @param tour_path An object of type 'tour_path' from the tourr package.
#'   Defaults to `tourr::grand_tour(2)`.
#' @param rescale Logical. Whether to rescale the data as in [animate_anchor()].
#' @param max_bases Number of bases of the tour path to generate.
#' @param size Size of the points.
#' @param hollow_alpha Opacity used for points drawn hollow in
#'   [animate_anchor()], such as the training data added by
#'   [make_anchor_tour()].
#' @param ... Additional arguments passed to [detourr::show_scatter()].
#'
#' @details
#' `detourr` draws every point with the same size and opacity and ignores the
#' alpha channel of colours. To keep the distinctions of [animate_anchor()],
#' semi-transparent colours are blended with the background colour, hollow
#' points are faded with `hollow_alpha`, and points are drawn from the most to
#' the least faded, with the boxes and the point of interest drawn last.
#'
#' @return A `detourr` htmlwidget.
#' @examples
#' \donttest{
#' if (requireNamespace("detourr", quietly = TRUE)) {
#'   set.seed(145)
#'   dataset <- data.frame(x = runif(50), y = runif(50), z = runif(50))
#'   dataset$cls <- ifelse(dataset$x + dataset$y > 1, "high", "low")
#'   model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
#'
#'   result <- make_anchors(
#'     dataset = dataset,
#'     cols = c("x", "y", "z"),
#'     instance = dataset[1, c("x", "y", "z")],
#'     model_func = model_func,
#'     class_col = "cls",
#'     n_bins = 4,
#'     perturb_step = 0.02
#'   )
#'   tour <- make_anchor_tour(result, id = 1)
#'   explore_anchor(tour)
#' }
#' }
#' @export
explore_anchor <- function(
  x,
  tour_path = tourr::grand_tour(2),
  rescale = TRUE,
  max_bases = 10,
  size = 1,
  hollow_alpha = 0.3,
  ...
) {
  rlang::check_installed("detourr", reason = "to explore anchors interactively")
  if (!S7::S7_inherits(x, anchor_tour)) {
    cli::cli_abort("{.arg x} must be an {.cls anchor_tour}")
  }
  data <- as.data.frame(tour_points(x, rescale))
  cols <- colnames(data)
  background <- list(...)$background_colour
  if (is.null(background)) background <- "white"

  rgba <- grDevices::col2rgb(x@tour_vis_colors, alpha = TRUE) / 255
  alpha <- rgba[4, ]
  hollow <- x@tour_point_shapes %in% c(1, 0, 2, 5, 6)
  alpha[hollow] <- alpha[hollow] * hollow_alpha
  bg <- grDevices::col2rgb(background) / 255
  flat <- rgba[1:3, , drop = FALSE] * rep(alpha, each = 3) +
    as.vector(bg) * rep(1 - alpha, each = 3)
  data$tour_colour <- grDevices::rgb(flat[1, ], flat[2, ], flat[3, ])

  # Later points are drawn on top: faded points first, then the opaque ones,
  # then the box vertices and the point of interest.
  n_fixed <- max(c(0, x@box_indices, x@instance_indices))
  rank <- ifelse(seq_len(nrow(data)) <= n_fixed, 2, alpha)
  ord <- order(rank, seq_len(nrow(data)))
  data <- data[ord, , drop = FALSE]
  rownames(data) <- NULL
  edges <- x@tour_vis_data$edges
  if (!is.null(edges)) {
    edges[] <- match(edges, ord)
  }

  detourr::detour(
    data,
    detourr::tour_aes(
      projection = tidyselect::all_of(cols),
      colour = I(.data$tour_colour)
    )
  ) |>
    detourr::tour_path(tour_path, max_bases = max_bases) |>
    detourr::show_scatter(edges = edges, size = size, ...)
}
