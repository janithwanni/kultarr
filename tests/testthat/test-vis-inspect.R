vis_fixture <- function(p = 2, n_inst = 1) {
  set.seed(145)
  cols <- paste0("x", seq_len(p))
  d <- as.data.frame(matrix(runif(200 * p), ncol = p, dimnames = list(NULL, cols)))
  model_func <- function(data) {
    factor(ifelse(data$x2 > 0.15 + 0.8 * data$x1, "B", "A"), c("A", "B"))
  }
  d$cls <- model_func(d)
  inst <- as.data.frame(matrix(0.5, nrow = n_inst, ncol = p, dimnames = list(NULL, cols)))
  inst$x1 <- c(0.6, 0.3)[seq_len(n_inst)]
  inst$x2 <- c(0.55, 0.2)[seq_len(n_inst)]
  res <- make_anchors(
    dataset = d, cols = cols, instance = inst, model_func = model_func,
    class_col = "cls", n_bins = 6, perturb_distance = 0.2,
    perturb_step = if (p > 2) 0.05 else 0.02
  )
  list(data = d, model_func = model_func, result = res)
}

builds <- function(p) {
  expect_no_error(ggplot2::ggplot_build(p))
}

describe("kultarr_palette", {
  it("should return colours in a fixed order and refuse too many", {
    expect_equal(kultarr_palette(2), c("#0072B2", "#E69F00"))
    expect_error(kultarr_palette(7), "6 class colours")
  })
})

describe("anchor layers", {
  fx <- vis_fixture()
  it("should draw the anchor, neighbourhood and instance", {
    p <- ggplot2::ggplot(fx$data, ggplot2::aes(x1, x2, colour = cls)) +
      ggplot2::geom_point() +
      geom_neighbourhood(fx$result) +
      geom_anchor(fx$result) +
      geom_instance(fx$result, label = TRUE) +
      scale_colour_kultarr()
    builds(p)
    b <- ggplot2::ggplot_build(p)
    rect <- b$data[[3]]
    a <- anchor_table(fx$result)
    expect_equal(c(rect$xmin, rect$xmax), c(a$lower[1], a$upper[1]))
    expect_equal(b$data[[4]]$x, 0.6)
  })
  it("should ask for cols with more than two features", {
    fx3 <- vis_fixture(p = 3)
    expect_error(geom_anchor(fx3$result), "two features")
    expect_no_error(geom_anchor(fx3$result, cols = c("x1", "x3")))
  })
})

describe("vis_history", {
  fx <- vis_fixture()
  it("should plot every box and mark the chosen one", {
    p <- vis_history(fx$result, show_box = FALSE)
    builds(p)
    b <- ggplot2::ggplot_build(p)
    n_points <- vapply(b$data, nrow, integer(1))
    expect_true(nrow(fx$result$reward_history) %in% n_points)
  })
  it("should mark the box of the original objective with tau", {
    p <- vis_history(fx$result, tau = 0.95, show_box = FALSE)
    builds(p)
    picks <- p$layers[[length(p$layers)]]$data
    expect_setequal(picks$who, c("chosen anchor", "widest box above tau"))
    expect_gte(picks$prec[picks$who == "widest box above tau"], 0.95)
  })
  it("should add the box panel and link it interactively", {
    skip_if_not_installed("patchwork")
    expect_s3_class(vis_history(fx$result), "patchwork")
    skip_if_not_installed("ggiraph")
    expect_s3_class(vis_history(fx$result, interactive = TRUE), "girafe")
  })
  it("should refuse interactive plots without two features", {
    fx3 <- vis_fixture(p = 3)
    expect_error(vis_history(fx3$result, interactive = TRUE), "two features")
  })
  it("should need one anchor", {
    fx2 <- vis_fixture(n_inst = 2)
    expect_error(vis_history(fx2$result), "Pick one anchor")
    builds(vis_history(fx2$result, id = 2, show_box = FALSE))
  })
})

describe("vis_cutpoints", {
  fx <- vis_fixture()
  it("should draw every candidate cutpoint", {
    p <- vis_cutpoints(fx$result)
    builds(p)
    segs <- ggplot2::ggplot_build(p)$data[[2]]
    expect_equal(nrow(segs), nrow(anchor_cutpoints(fx$result)))
  })
  it("should give slab shares between 0 and 1", {
    slabs <- vis_cutpoints(fx$result)$layers[[1]]$data
    expect_true(all(slabs$share >= 0 & slabs$share <= 1, na.rm = TRUE))
  })
})

describe("vis_rule_check", {
  fx <- vis_fixture()
  it("should label the plot with the coverage on the data", {
    p <- vis_rule_check(fx$result, fx$data, fx$model_func)
    builds(p)
    ev <- evaluate_anchor(fx$result, fx$data, fx$model_func)
    labels <- unlist(lapply(p$layers, function(l) l$aes_params$label))
    expect_match(labels, sprintf("coverage %.1f%%", 100 * ev$coverage), fixed = TRUE)
  })
  it("should accept underlay layers", {
    under <- list(ggplot2::geom_hline(yintercept = 0.5))
    p <- vis_rule_check(fx$result, fx$data, fx$model_func, underlay = under)
    expect_s3_class(p$layers[[1]]$geom, "GeomHline")
  })
})

describe("vis_anchor_pairs", {
  fx <- vis_fixture(p = 3)
  it("should draw every pair with the data or the perturbations", {
    builds(vis_anchor_pairs(fx$result, dataset = fx$data, class_col = "cls"))
    builds(vis_anchor_pairs(fx$result))
    builds(vis_anchor_pairs(fx$result, dataset = fx$data, density = FALSE))
  })
  it("should draw the anchor in every off-diagonal panel", {
    p <- vis_anchor_pairs(fx$result, dataset = fx$data, class_col = "cls")
    rects <- p$layers[[4]]$data
    expect_equal(nrow(rects), 6)
  })
  it("should highlight the points inside the anchor on all features", {
    p <- vis_anchor_pairs(fx$result, dataset = fx$data, class_col = "cls",
                          highlight = TRUE)
    builds(p)
    tbl <- anchor_table(fx$result)
    inside <- Reduce(`&`, lapply(seq_len(nrow(tbl)), function(k) {
      z <- fx$data[[tbl$feature[k]]]
      z > tbl$lower[k] & z < tbl$upper[k]
    }))
    # one row per off-diagonal panel for every point inside the anchor
    expect_equal(nrow(p$layers[[2]]$data), 6 * sum(inside))
    expect_true(all(p$layers[[2]]$data$inside))
    expect_false(any(p$layers[[1]]$data$inside))
  })
})

describe("vis_importance", {
  fx <- vis_fixture(n_inst = 2)
  it("should draw bars for one anchor and a heatmap for several", {
    bars <- vis_importance(fx$result, id = 1)
    builds(bars)
    expect_s3_class(bars$layers[[1]]$geom, "GeomCol")
    heat <- vis_importance(fx$result)
    builds(heat)
    expect_s3_class(heat$layers[[1]]$geom, "GeomTile")
  })
})

describe("vis_sweep", {
  set.seed(145)
  d <- data.frame(x = runif(50), y = runif(50))
  model_func <- function(data) ifelse(data$x + data$y > 1, "high", "low")
  d$cls <- model_func(d)
  sw <- anchor_sweep(d, c("x", "y"), data.frame(x = 0.6, y = 0.6), model_func,
                     "cls", expand.grid(perturb_distance = c(0.1, 0.2),
                                        n_bins = c(4, 8)),
                     perturb_step = 0.02)
  it("should draw one panel per setting", {
    p <- vis_sweep(sw)
    builds(p)
    expect_equal(nrow(p$data), 4)
    expect_equal(length(unique(ggplot2::ggplot_build(p)$data[[1]]$PANEL)), 4)
  })
  it("should reject unknown facet columns", {
    expect_error(vis_sweep(sw, x = "radius"), "radius")
  })
})

describe("vis_anchor colours", {
  it("should colour classes with the kultarr palette", {
    fx <- vis_fixture()
    p <- vis_anchor(fx$result)[[1]]
    b <- ggplot2::ggplot_build(p)
    pts <- b$data[[1]]
    expect_setequal(unique(pts$colour), kultarr_palette(2))
  })
  it("should use the same palette for the dataset's classes", {
    fx <- vis_fixture()
    p <- vis_anchor(fx$result, dataset = fx$data, class_col = "cls")[[1]]
    cols <- unlist(lapply(ggplot2::ggplot_build(p)$data[1:2], `[[`, "colour"))
    expect_true(all(unique(cols) %in% kultarr_palette(2)))
  })
  it("should fall back to viridis for more than six classes", {
    set.seed(1)
    d <- data.frame(x = runif(80), y = runif(80))
    model_func <- function(data) factor(pmin(floor(data$x * 8), 7), 0:7)
    d$cls <- model_func(d)
    res <- make_anchors(d, c("x", "y"), data.frame(x = 0.5, y = 0.5),
                        model_func, "cls", perturb_distance = 0.45,
                        perturb_step = 0.05)
    p <- vis_anchor(res)[[1]]
    expect_no_error(ggplot2::ggplot_build(p))
    expect_s3_class(p$scales$get_scales("colour"), "ScaleDiscrete")
    expect_false(any(ggplot2::ggplot_build(p)$data[[1]]$colour %in% kultarr_palette()))
  })
})
