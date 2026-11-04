library(geozoo)
library(dplyr)

N_POINTS <- 250
N_DIM <- 4
# Make a 3d dataset
set.seed(144)
cube <- cube.solid.random(N_DIM, N_POINTS)
cube <- cube$points |> `colnames<-`(paste0("Var", seq(N_DIM))) |> tibble::as_tibble()

dataset <- cube |>
  mutate(
    S2 = Var1 + 0.1 * sin(20 * Var1),
    class = factor(Var2 > S2),
    id = row_number()
  ) |>
  select(id, V1 = Var1, V2 = Var2, V3 = Var3, V4 = Var4, class)

set.seed(145)
train_indices <- sample(seq(1,N_POINTS), N_POINTS * 0.8)
train_data <- dataset[train_indices, ]
test_data <- dataset[-train_indices, ]

cube_sim <- list(
  dataset = dataset,
  train = train_data,
  test = test_data,
  train_indices = train_indices
)

saveRDS(cube_sim, here::here("tests/test_data/cube_sim.rds"))
