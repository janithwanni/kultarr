describe("box_counts", {
  it("should match satisfies() for every box in the state space", {
    # Arrange
    set.seed(42)
    d <- data.frame(x = runif(40), y = runif(40), z = runif(40))
    cols <- c("x", "y", "z")
    perturbs <- generate_perturbations(d, d[1, ], cols, 0.1, 0.02)
    state_space <- generate_environment(
      perturbs,
      d[1, ],
      cols,
      define_bin_edges(perturbs, cols, 6)
    )
    hits <- perturbs$x > perturbs$y

    # Act
    binned <- bin_index(perturbs, cols, state_space)
    tables <- build_count_tables(binned, hits)
    nodes <- expand.grid(lapply(state_space, seq_along))

    # Assert
    for (r in seq_len(nrow(nodes))) {
      node <- unlist(nodes[r, ])
      anchor <- envir_to_bounds(node, state_space, cols) |>
        create_anchor_inst(cols)
      inside <- satisfies(anchor, perturbs)
      lo <- lapply(seq_along(cols), function(j) {
        2L * match(state_space[[2 * j - 1]][node[2 * j - 1]], binned$cuts[[j]]) + 1L
      })
      hi <- lapply(seq_along(cols), function(j) {
        2L * match(state_space[[2 * j]][node[2 * j]], binned$cuts[[j]]) - 1L
      })
      counts <- box_counts(lo, hi, tables)
      expect_equal(counts$total, sum(inside))
      expect_equal(counts$hits, sum(inside & hits))
    }
  })
})

describe("run_bfs", {
  it("should find the maximum reward of an exhaustive get_reward search", {
    # Arrange
    set.seed(7)
    d <- data.frame(x = runif(40), y = runif(40))
    cols <- c("x", "y")
    model_func <- function(data) {
      factor(ifelse(data$x + data$y > 1, "high", "low"), levels = c("high", "low"))
    }
    instance <- d[1, ]
    target <- as.character(model_func(instance))
    perturbs <- generate_perturbations(d, instance, cols, 0.2, 0.01)
    state_space <- generate_environment(
      perturbs,
      instance,
      cols,
      define_bin_edges(perturbs, cols, 8)
    )

    # Act
    res <- run_bfs(
      perturbs,
      state_space,
      cols,
      hits = as.character(model_func(perturbs)) == target
    )

    # Assert
    nodes <- expand.grid(lapply(state_space, seq_along))
    brute <- vapply(seq_len(nrow(nodes)), function(r) {
      envir_to_bounds(unlist(nodes[r, ]), state_space, cols) |>
        create_anchor_inst(cols) |>
        get_reward(model_func, perturbs, match(target, c("high", "low"))) |>
        (\(x) x$reward)()
    }, numeric(1))
    expect_equal(res$final_anchor$reward, max(brute))
    expect_equal(nrow(res$reward_history), nrow(nodes))
  })
})

describe("prune_state_space", {
  # Arrange
  set.seed(11)
  d <- data.frame(x = runif(40), y = runif(40), z = runif(40))
  cols <- c("x", "y", "z")
  perturbs <- generate_perturbations(d, d[1, ], cols, 0.15, 0.01)
  state_space <- generate_environment(
    perturbs,
    d[1, ],
    cols,
    define_bin_edges(perturbs, cols, 12)
  )
  hits <- perturbs$x + 0.5 * perturbs$y > 0.4 + perturbs$z

  # Act
  pruned <- prune_state_space(perturbs, cols, state_space, hits)

  it("should only remove cutpoints and keep at least one per bound", {
    for (b in names(state_space)) {
      expect_true(all(pruned[[b]] %in% state_space[[b]]))
      expect_gte(length(pruned[[b]]), 1)
    }
    expect_lt(sum(lengths(pruned)), sum(lengths(state_space)))
  })

  it("should keep the maximum reward of the exhaustive search", {
    full <- run_bfs(perturbs, state_space, cols, hits)
    reduced <- run_bfs(perturbs, pruned, cols, hits)
    expect_equal(reduced$final_anchor$reward, full$final_anchor$reward)
  })
})

describe("search strategies", {
  # Arrange
  set.seed(5)
  d <- data.frame(x = runif(40), y = runif(40), z = runif(40))
  cols <- c("x", "y", "z")
  perturbs <- generate_perturbations(d, d[2, ], cols, 0.15, 0.01)
  state_space <- generate_environment(
    perturbs,
    d[2, ],
    cols,
    define_bin_edges(perturbs, cols, 16)
  )
  hits <- perturbs$x > 0.5 & perturbs$z < 0.6

  # Act
  full <- run_bfs(perturbs, state_space, cols, hits)
  coarse <- search_lattice(
    make_box_evaluator(perturbs, state_space, cols, hits),
    lapply(lengths(state_space, use.names = FALSE), coarse_indices, 3)
  )

  for (s in c("refine", "coordinate")) {
    it(paste(s, "should improve on the coarse search without beating exhaustive"), {
      res <- run_bfs(perturbs, state_space, cols, hits, search = s)
      expect_lte(res$final_anchor$reward, full$final_anchor$reward + 1e-12)
      expect_gte(res$final_anchor$reward, max(coarse$history$reward))
      expect_true(validate_bound(res$final_anchor, cols, d[2, cols]))
    })
  }

  it("should be deterministic", {
    a <- run_bfs(perturbs, state_space, cols, hits, search = "coordinate")
    b <- run_bfs(perturbs, state_space, cols, hits, search = "coordinate")
    expect_identical(a, b)
  })
})
