box_tbl <- function(lower, upper) {
  rbind(
    as.data.frame(as.list(lower)) |> dplyr::mutate(bound = "lower"),
    as.data.frame(as.list(upper)) |> dplyr::mutate(bound = "upper")
  )
}

# Every edge of a box should join two vertices that differ in exactly one
# feature, and both vertices should belong to the same box.
expect_axis_parallel_edges <- function(points, edges) {
  points <- as.matrix(points)
  n_diff <- apply(edges, 1, function(e) sum(points[e[1], ] != points[e[2], ]))
  expect_true(all(n_diff == 1))
}

make_result <- function(p, n_inst = 2) {
  set.seed(145)
  cols <- paste0("x", seq_len(p))
  dataset <- as.data.frame(matrix(runif(200 * p), ncol = p, dimnames = list(NULL, cols)))
  model_func <- function(data) ifelse(data$x1 + 0.5 * data$x2 > 0.7, "hi", "lo")
  dataset$cls <- model_func(dataset)
  instance <- as.data.frame(matrix(0.5, nrow = n_inst, ncol = p, dimnames = list(NULL, cols)))
  instance$x1 <- seq(0.4, 0.6, length.out = n_inst)
  list(
    dataset = dataset,
    result = make_anchors(
      dataset = dataset,
      cols = cols,
      instance = instance,
      model_func = model_func,
      class_col = "cls",
      n_bins = 4,
      perturb_step = if (p > 2) 0.04 else 0.01
    )
  )
}

describe("box_geometry", {
  it("should give 2^p vertices and p * 2^(p-1) axis parallel edges", {
    for (p in 2:5) {
      lower <- stats::setNames(seq_len(p) * 0.1, paste0("x", seq_len(p)))
      upper <- lower + seq_len(p)
      geom <- box_geometry(lower, upper)
      expect_equal(nrow(geom$points), 2^p)
      expect_equal(nrow(geom$edges), p * 2^(p - 1))
      expect_axis_parallel_edges(geom$points, geom$edges)
      expect_equal(unname(apply(geom$points, 2, min)), unname(lower))
      expect_equal(unname(apply(geom$points, 2, max)), unname(upper))
    }
  })
  it("should keep the p edges at the vertex closest to the instance for corner", {
    lower <- c(x1 = 0, x2 = 0, x3 = 0, x4 = 0)
    upper <- c(x1 = 1, x2 = 1, x3 = 1, x4 = 1)
    geom <- box_geometry(lower, upper, instance = c(x1 = 0.9, x2 = 0.1, x3 = 0.8, x4 = 0.2), edges = "corner")
    expect_equal(nrow(geom$points), 5)
    expect_equal(nrow(geom$edges), 4)
    expect_axis_parallel_edges(geom$points, geom$edges)
    corner <- which(tabulate(c(geom$edges), nbins = 5) == 4)
    expect_equal(unlist(geom$points[corner, ]), c(x1 = 1, x2 = 0, x3 = 1, x4 = 0))
  })
  it("should match the vertex order of expand.grid", {
    lower <- c(a = 1, b = 2, c = 3)
    upper <- c(a = 4, b = 5, c = 6)
    geom <- box_geometry(lower, upper)
    grid <- expand.grid(a = c(1, 4), b = c(2, 5), c = c(3, 6))
    expect_equal(as.matrix(geom$points), as.matrix(grid), ignore_attr = TRUE)
  })
})

describe("bounding_box", {
  inst <- data.frame(x1 = 0.5, x2 = 0.5, x3 = 0.5)
  bounds <- box_tbl(c(x1 = 0, x2 = 0, x3 = 0), c(x1 = 1, x2 = 1, x3 = 1))

  it("should reject colour vectors of the wrong length", {
    expect_error(bounding_box(bounds, inst, rep("red", 5), "black"), "point_colors")
    expect_error(bounding_box(bounds, inst, "red", rep("black", 5)), "edges_colors")
    expect_no_error(bounding_box(bounds, inst, rep("red", 8), rep("black", 12)))
  })
  it("should reject a table holding several anchors", {
    two <- rbind(bounds |> dplyr::mutate(id = 1), bounds |> dplyr::mutate(id = 2))
    expect_error(bounding_box(two, inst, "red", "black"), "2 anchors")
  })
  it("should not depend on the order of the lower and upper rows", {
    a <- bounding_box(bounds, inst, "red", "black")
    b <- bounding_box(bounds[2:1, ], inst, "red", "black")
    expect_equal(a@box$points, b@box$points)
  })
  it("should ignore columns of the instance that are not in the bounds", {
    box <- bounding_box(bounds, cbind(inst, cls = "a"), "red", "black")
    expect_equal(colnames(box@box$points), c("x1", "x2", "x3"))
  })
})

describe("anchor_tour", {
  it("should offset the edges of each box by the vertices before it", {
    for (p in 2:4) {
      cols <- paste0("x", seq_len(p))
      inst <- as.data.frame(as.list(stats::setNames(rep(0.5, p), cols)))
      boxes <- lapply(1:3, function(k) {
        bounding_box(
          box_tbl(stats::setNames(rep(k, p), cols), stats::setNames(rep(k + 0.5, p), cols)),
          inst,
          "red",
          "black"
        )
      })
      data <- as.data.frame(matrix(runif(10 * p), ncol = p, dimnames = list(NULL, cols)))
      tour <- anchor_tour(bounding_boxes(boxes), data, "blue")
      points <- tour@tour_vis_data$points
      edges <- tour@tour_vis_data$edges

      expect_equal(tour@box_indices, 2^p * 1:3)
      expect_equal(nrow(edges), 3 * p * 2^(p - 1))
      expect_true(max(edges) <= 3 * 2^p)
      expect_axis_parallel_edges(points, edges)
      # both ends of every edge lie in the same box
      box_of <- matrix(findInterval(edges - 1, c(0, tour@box_indices)), ncol = 2)
      expect_equal(box_of[, 1], box_of[, 2])
      expect_equal(nrow(points), 3 * 2^p + 1 + 10)
      expect_equal(length(tour@tour_vis_colors), nrow(points))
      expect_equal(length(tour@tour_point_shapes), nrow(points))
      expect_equal(length(tour@tour_edges_colors), nrow(edges))
    }
  })
  it("should reject aesthetics of the wrong length", {
    inst <- data.frame(x1 = 0.5, x2 = 0.5)
    box <- bounding_box(box_tbl(c(x1 = 0, x2 = 0), c(x1 = 1, x2 = 1)), inst, "red", "black")
    data <- data.frame(x1 = runif(4), x2 = runif(4))
    expect_error(anchor_tour(box, data, rep("blue", 3)), "point_colors")
    expect_error(anchor_tour(box, data, "blue", point_shapes = 1:3), "point_shapes")
    expect_error(anchor_tour(box, data, "blue", point_sizes = 1:3), "point_sizes")
  })
  it("should only use the columns of the boxes from data", {
    inst <- data.frame(x1 = 0.5, x2 = 0.5)
    box <- bounding_box(box_tbl(c(x1 = 0, x2 = 0), c(x1 = 1, x2 = 1)), inst, "red", "black")
    data <- data.frame(cls = "a", x2 = runif(4), x1 = runif(4))
    tour <- anchor_tour(box, data, "blue")
    expect_equal(colnames(tour@tour_vis_data$points), c("x1", "x2"))
    expect_error(anchor_tour(box, data[, c("cls", "x1")], "blue"), "x2")
  })
})

describe("make_anchors", {
  it("should label each instance and store it", {
    fx <- make_result(p = 2, n_inst = 3)
    expect_equal(unique(fx$result$final_anchor$id), 1:3)
    expect_equal(fx$result$instance$id, 1:3)
    expect_equal(colnames(fx$result$instance), c("id", "x1", "x2"))
  })
})

describe("anchor_importance", {
  it("should compare the side lengths of the anchor and the neighbourhood", {
    result <- list(
      final_anchor = box_tbl(c(x = 0.2, y = 0), c(x = 0.4, y = 1)) |> dplyr::mutate(id = 1),
      perturb_bounds = box_tbl(c(x = 0, y = 0), c(x = 1, y = 1)) |> dplyr::mutate(id = 1),
      perturbs = data.frame()
    )
    imp <- anchor_importance(result)
    expect_equal(imp$importance, c(0.8, 0))
    expect_equal(imp$feature, c("x", "y"))
  })
  it("should clip anchors that reach past the neighbourhood", {
    result <- list(
      final_anchor = box_tbl(c(x = -0.1, y = 0.5), c(x = 1.1, y = 1)) |> dplyr::mutate(id = 1),
      perturb_bounds = box_tbl(c(x = 0, y = 0), c(x = 1, y = 1)) |> dplyr::mutate(id = 1),
      perturbs = data.frame()
    )
    expect_equal(anchor_importance(result)$importance, c(0, 0.5))
  })
})

describe("anchor_perturbs", {
  it("should mark the perturbations inside the anchor", {
    fx <- make_result(p = 2)
    perturbs <- anchor_perturbs(fx$result, id = 1)
    b <- anchor_bounds(fx$result, 1)
    expected <- perturbs$x1 > b$lower[["x1"]] & perturbs$x1 < b$upper[["x1"]] &
      perturbs$x2 > b$lower[["x2"]] & perturbs$x2 < b$upper[["x2"]]
    expect_equal(perturbs$inside, expected)
  })
  it("should reproduce the precision and coverage of each anchor", {
    for (p in 2:3) {
      fx <- make_result(p = p)
      perturbs <- anchor_perturbs(fx$result)
      for (i in unique(perturbs$id)) {
        b <- anchor_bounds(fx$result, i)
        pert <- perturbs[perturbs$id == i, ]
        target <- ifelse(fx$result$instance$x1[fx$result$instance$id == i] + 0.25 > 0.7, "hi", "lo")
        expect_equal(mean(pert$inside), b$cover, tolerance = 1e-8)
        expect_equal(mean(pert$preds[pert$inside] == target), b$prec, tolerance = 1e-8)
      }
    }
  })
})

describe("anchor_basis", {
  fx <- make_result(p = 4, n_inst = 1)
  it("should give an orthonormal p x 2 basis", {
    for (method in c("importance", "guided")) {
      basis <- anchor_basis(fx$result, 1, method)
      expect_equal(dim(basis), c(4, 2))
      expect_equal(rownames(basis), paste0("x", 1:4))
      expect_equal(crossprod(basis), diag(2), tolerance = 1e-6, ignore_attr = TRUE)
    }
  })
  it("should pick the two most restricted features for importance", {
    imp <- anchor_importance(fx$result)
    basis <- anchor_basis(fx$result, 1, "importance")
    top <- sort(order(imp$importance, decreasing = TRUE)[1:2])
    expect_equal(which(rowSums(basis) == 1), stats::setNames(top, paste0("x", top)))
  })
})

describe("vis_anchor", {
  it("should draw one plot per anchor in two dimensions", {
    fx <- make_result(p = 2)
    plots <- vis_anchor(fx$result, dataset = fx$dataset, class_col = "cls")
    expect_named(plots, c("1", "2"))
    for (p in plots) {
      expect_s3_class(p, "ggplot")
      expect_no_error(ggplot2::ggplot_build(p))
    }
    expect_equal(plots[[1]]$labels$x, "x1")
  })
  it("should accept the older list of results and instance row numbers", {
    fx <- make_result(p = 2, n_inst = 1)
    plots <- vis_anchor(anchors = list(fx$result, fx$result), dataset = fx$dataset, instance = 1)
    expect_length(plots, 2)
  })
  it("should project anchors with more than two features", {
    fx <- make_result(p = 4, n_inst = 1)
    for (edges in c("all", "corner")) {
      plot <- vis_anchor(fx$result, edges = edges, basis = "guided")[[1]]
      built <- ggplot2::ggplot_build(plot)
      expect_equal(plot$labels$x, "P1")
      # perturbations, neighbourhood, anchor, instance, axis glyph and labels
      n_edges <- if (edges == "all") 4 * 2^3 else 4
      expect_equal(nrow(built$data[[3]]), n_edges)
    }
    expect_equal(vis_anchor(fx$result, cols = c("x1", "x3"))[[1]]$labels$x, "x1")
  })
  it("should reject unknown ids and columns", {
    fx <- make_result(p = 2)
    expect_error(vis_anchor(fx$result, id = 5), "Unknown anchor")
    expect_error(vis_anchor(fx$result, cols = c("x1", "z")), "not part of the anchor")
  })
})

describe("rule_rect_layers", {
  it("should draw one rectangle per anchor", {
    fx <- make_result(p = 2)
    layer <- rule_rect_layers(fx$result$final_anchor)
    expect_equal(nrow(layer[[1]]$data), 2)
  })
  it("should need cols when there are more than two features", {
    fx <- make_result(p = 3, n_inst = 1)
    expect_error(rule_rect_layers(fx$result$final_anchor), "cols")
    layer <- rule_rect_layers(fx$result$final_anchor, cols = c("x1", "x3"))
    b <- anchor_bounds(fx$result, 1)
    expect_equal(layer[[1]]$data$ymax, b$upper[["x3"]])
  })
})

describe("make_anchor_tour", {
  fx <- make_result(p = 3, n_inst = 1)
  it("should hold the anchor, the neighbourhood, the instance and perturbations", {
    tour <- make_anchor_tour(fx$result, 1, dataset = fx$dataset)
    expect_equal(tour@box_indices, c(8, 16))
    expect_equal(tour@instance_indices, 17)
    points <- tour_points(tour, rescale = TRUE)
    # the neighbourhood is the unit cube after rescaling
    expect_equal(unname(apply(points[9:16, ], 2, range)), matrix(c(0, 1), 2, 3))
    expect_true(all(points[-(1:17), ] >= 0 & points[-(1:17), ] <= 1))
  })
  it("should restrict the tour to the chosen features", {
    tour <- make_anchor_tour(fx$result, 1, cols = c("x1", "x2"), edges = "corner")
    expect_equal(colnames(tour@tour_vis_data$points), c("x1", "x2"))
    expect_equal(nrow(tour@tour_vis_data$edges), 4)
  })
})

describe("explore_anchor", {
  skip_if_not_installed("detourr")
  fx <- make_result(p = 3, n_inst = 1)
  tour <- make_anchor_tour(fx$result, 1, dataset = fx$dataset)
  widget <- explore_anchor(tour)
  shown <- as.matrix(widget$x$dataset)
  it("should draw faded points first and the boxes and instance last", {
    original <- scale(tour_points(tour, rescale = TRUE), scale = FALSE)
    n <- nrow(original)
    # detourr centres the data and scales it by a constant factor
    k <- shown[n, 1] / original[17, 1]
    expect_equal(unname(shown[(n - 16):n, ]), unname(k * original[1:17, ]))
  })
  it("should keep every edge on the vertices of its box", {
    edges <- as.matrix(widget$x$config$edges)
    expect_equal(nrow(edges), nrow(tour@tour_vis_data$edges))
    expect_true(all(edges > nrow(shown) - 17))
    expect_axis_parallel_edges(shown, edges)
  })
  it("should show faded and hollow points as light, opaque colours", {
    colours <- widget$x$mapping$colour
    expect_true(all(grepl("^#[0-9A-F]{6}$", colours)))
    lightness <- colSums(grDevices::col2rgb(colours))
    n <- length(colours)
    # the most faded points are drawn first, the opaque perturbations inside
    # the anchor just before the boxes
    expect_gt(mean(lightness[1:10]), mean(lightness[(n - 26):(n - 17)]))
  })
})
