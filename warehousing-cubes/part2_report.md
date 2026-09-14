# Data Analytics I, Assignment 2, Part 2

U.S. census survey data, 299,285 rows and 42 columns. The class label is `income`, split 280,717 `<=50K` to 18,568 `>50K`, so the target class is 6.20% of the data. `instance_weight` is a sampling weight and is excluded from every dimension set.

All code is in `Part2.ipynb`. Concept hierarchies live in `concept_hierarchies.json`.

## Attribute-oriented induction

### Concept hierarchies

Seven attributes have authored hierarchies, each two levels deep, stored as data rather than hard-coded:

| attribute | levels | cardinalities |
|---|---|---|
| age | age -> age_group -> age_broad | 91 -> 7 -> 4 |
| education | education -> education_group -> education_broad | 17 -> 7 -> 3 |
| marital_status | marital_status -> marital_group -> marital_broad | 7 -> 4 -> 2 |
| class_of_worker | class_of_worker -> worker_sector -> worker_broad | 9 -> 5 -> 2 |
| occupation_code_major | occupation_code_major -> occupation_class -> occupation_broad | 15 -> 7 -> 5 |
| industry_code_major | industry_code_major -> industry_sector -> industry_broad | 24 -> 11 -> 4 |
| weeks_worked_in_year | weeks_worked_in_year -> weeks_group -> weeks_broad | 53 -> 6 -> 3 |

Categorical levels are child -> parent maps. Numeric levels (`age`, `weeks_worked_in_year`) are inclusive bins. A value that no level covers raises rather than silently passing through, so a gap in a hierarchy shows up immediately.

The dataset ships four detailed/summary column pairs, which are used to check the generalization code against hierarchies nobody wrote. Each pair is turned into a hierarchy derived from the data, and `generalize()` has to reproduce the summary column exactly:

| pair | rows reproduced |
|---|---|
| industry_code_detailed -> industry_code_major | 299,285 of 299,285 |
| occupation_code_detailed -> occupation_code_major | 299,285 of 299,285 |
| household_family_status -> household_summary | 299,006 of 299,285 |
| state_prev_residence -> region_prev_residence | 297,311 of 299,285 |

The two shortfalls are not generalization errors. Some child values have several parents in the data and so are not hierarchy members at all: `In group quarters` appears under 7 different household summaries (279 rows), and `?` and `Abroad` each appear under 2 regions (1,974 rows together). Those values are held out and reported rather than being forced into a single parent.

### The algorithm

`attribute_oriented_induction()` takes the task-relevant data (rows of the target class), then applies the two standard operations. An attribute whose distinct count exceeds `attr_threshold` is generalized one level; if it is already at the top of its hierarchy it is removed. Once every attribute is within threshold, the generalized tuples are counted, and while the relation is larger than `table_threshold` the highest-cardinality attribute is climbed again, or removed if it cannot climb.

t-weight is a tuple's share of the target class. d-weight is its share against the contrasting class, `n_target / (n_target + n_contrast)`.

### Run A: generalize as far as the hierarchies allow

12 attributes, `attr_threshold=8`, `table_threshold=500`. `country_birth_father` is removed at the first step (43 values, no hierarchy). Four more attributes are removed later because they sit at the top of their hierarchy and the relation is still too large: `tax_filer_status`, `race`, `occupation_code_major`, `citizenship`. Seven survive, giving a 330-tuple relation over `education_broad`, `age_broad`, `marital_broad`, `worker_broad`, `industry_broad`, `weeks_broad`, `sex`. t-weights sum to 1.000000.

The two strongest characteristic rules describe the same person a decade apart:

```
income(X) = ">50K"  =>  education_broad = "College degree or higher" AND age_broad = "Prime working age 25-44"
                        AND marital_broad = "Married" AND worker_broad = "Employed"
                        AND industry_broad = "Service producing" AND weeks_broad = "Full year"
                        AND sex = "Male"        [t-weight: 10.91%]

    ... same conditions with age_broad = "Older working age 45-64"    [t-weight: 10.88%]
```

Those two tuples alone cover 21.8% of everyone earning over $50K. Every one of the top five characteristic tuples is married, employed, full year and male, which says more about who the survey counts as a high earner than about what causes the income.

The discriminant rules rank differently, because a common tuple is not necessarily a distinctive one:

```
education_broad = "College degree or higher" AND age_broad = "Older working age 45-64" AND marital_broad = "Married"
AND worker_broad = "Employed" AND industry_broad = "Goods producing" AND weeks_broad = "Full year" AND sex = "Male"
    =>  income(X) = ">50K"        [d-weight: 66.70%, n=779]
```

Against a 6.20% base rate that is a lift of about 10.8x. Notably the top discriminant tuple is *goods producing*, which does not appear in the top characteristic rules at all: it is a small group (779 target rows against 389 contrast rows) that is nonetheless mostly high earners, whereas the service-producing tuples are larger but more mixed. Characteristic rules find the typical, discriminant rules find the distinctive, and here they disagree.

### Run B: a tight relation-size threshold

Dropping `table_threshold` to 60 forces four more removals and leaves a 24-tuple relation over `education_broad`, `marital_broad`, `worker_broad`, `sex` — small enough to read whole. College-educated married employed men are 38.1% of the target class at a 48.4% d-weight; at the other end, women with no high school diploma who are not married and not employed have a d-weight of 0.03%. The same four attributes span a factor of roughly 1,600 in d-weight, which is the point of the exercise: aggressive generalization loses detail but the surviving contrast is still strong.

## BUC implementation

14 dimensions, cardinalities `[2, 5, 5, 10, 17, 7, 9, 8, 6, 8, 3, 3, 2, 2]`, a full cube of 139,676,866,560 cells. Dimension values are encoded to integer codes once, up front, so the cube computation works on an `int32` matrix and never touches strings.

### In-memory

`buc(matrix, cardinalities, minsup, measure=None)` is the textbook recursion. Write the aggregate for the current cell, then for each remaining dimension partition the current row set by that dimension (counting sort via `bincount` plus a stable `argsort`) and recurse into each partition that clears `minsup`. The measure defaults to `COUNT(*)`; when a measure column is supplied the aggregate is its sum. Partitions are carried as index arrays into the original matrix, so no row data is copied.

At `minsup=20000` this produces 32,468 cells from 74,546 partitions, with 42,079 partitions pruned before recursion — 56% of the work is cut off by the monotonicity of count. 32,468 cells out of 1.4e11 is what makes this an iceberg cube rather than a full one.

### Out-of-memory

`buc_paged(matrix, cardinalities, minsup, memory_bytes, spill_dir, measure=None)` takes the memory budget as a parameter and never holds more than that in a single resident partition. Rows become fixed-width records of dimension codes plus measure (64 bytes at 14 dimensions), so a partition's size on disk is known exactly from its count.

If the table fits the budget it runs resident and behaves like `buc()`. Otherwise the root is spilled and processed by `rec_disk`, which for each dimension makes one streaming pass to compute per-code counts and measure sums without loading anything, prunes codes below `minsup`, then makes a second streaming pass that buffers the children that fit the budget and writes the rest to their own spill files. Children are then recursed in turn: buffered ones in memory, spilled ones either read back whole if they now fit or recursed on disk if they do not. Each spill file is deleted as its subtree finishes, so disk use is bounded by the live path rather than the whole tree — the runs below end with zero leftover files.

The budget is chosen smallest-child-first, which maximises the number of children that stay resident for a given budget.

| budget | cells | same as in-memory | seconds | spills | MB written | peak resident | stream passes | disk nodes | leftover files |
|---|---|---|---|---|---|---|---|---|---|
| 32 MB | 32,468 | True | 80.0 | 0 | 0 | 19.2 MB | 0 | 0 | 0 |
| 8 MB | 32,468 | True | 81.4 | 234 | 1,976 | 8.4 MB | 544 | 113 | 0 |

The dataset is 19.2 MB as records, so 32 MB runs fully resident and 8 MB forces the spill path.

One caveat on `peak_resident_MB`: it measures the largest single resident partition, not total live bytes. Two things push the real peak above the budget. `rec_mem` holds a sorted copy at every recursion level, so the resident stack costs roughly the depth of the subtree; and in `rec_disk` the `bufs` dict holds up to a full budget of buffered children before `np.concatenate` briefly doubles whichever one is being recursed into. The budget bounds any single partition, not the sum of what is live at one instant.

### Verification

Both versions are checked against `GROUP BY CUBE (...) HAVING COUNT(*) >= minsup` in DuckDB. DuckDB materialises every group before `HAVING` filters, so it runs out of memory on the full 14 dimensions; the checks use smaller dimension sets at low `minsup` so the cubes are still substantial. The paged version is run at a 1 MB budget, far below the 8-11 MB these tables occupy, so every check goes through the spill path rather than the resident shortcut.

```
MATCH in-memory   6 dims, minsup=5000   BUC=474    DuckDB=474
MATCH in-memory   5 dims, minsup=1000   BUC=787    DuckDB=787
MATCH in-memory   7 dims, minsup=200    BUC=13558  DuckDB=13558
MATCH paged       6 dims, minsup=5000   BUC=474    DuckDB=474     (169 spills, 158 disk nodes)
MATCH paged       5 dims, minsup=1000   BUC=787    DuckDB=787     (89 spills, 55 disk nodes)
MATCH paged       7 dims, minsup=200    BUC=13558  DuckDB=13558   (364 spills, 274 disk nodes)
```

The two implementations are also compared directly at 14 dimensions, through the shared `iceberg_cube()` entry point, and agree on all 32,468 cells. That comparison is `same_cube()` rather than `==`: cells and counts must match exactly, but the measure is compared within a relative tolerance, because `buc()` adds the measure in row order and `buc_paged()` in partition order and float addition is not associative. With the default `COUNT(*)` measure the sums are exact integers, so the tolerance never fires and the two outputs are bitwise identical. The measure run below is where it earns its place.

### A non-count measure

Every cube above aggregates `COUNT(*)`. `instance_weight` is the CPS sampling weight, the number of people each record stands for, so passing it as the measure turns each cell into the population it represents rather than the rows it holds:

```
measure cube: 32468 cells, identical cell set and counts to the COUNT(*) cube
resident == paged under same_cube(): True
cells differing bitwise: 112 of 32468, worst relative difference 1.4e-14

     520,786,165  (rows 299285)  (apex)
     487,543,396  (rows 280717)  income=<=50K
     470,008,065  (rows 270860)  own_business_self_employed=0
     468,188,866  (rows 265347)  citizenship=Native- Born in the United States
     463,384,003  (rows 257830)  hispanic_origin=All other
```

Swapping the measure changes the aggregate and nothing else: the same 32,468 cells with the same counts, asserted cell for cell against the count cube. This is also the only run where `same_cube()`'s tolerance does any work — 112 of the 32,468 cells come back differing in the last bits, worst case 1.4e-14 relative, which is float non-associativity rather than a disagreement about the answer.

The apex is about twice the mid-90s US population because the file pools two survey years: year 94 sums to 258.7M and year 95 to 262.1M. That is a property of the data a count-only cube hides completely, and it is why `year` is worth carrying as a dimension.

## Performance analysis

![BUC performance](buc_performance.png)

Twelve dimensions throughout except where the dimension count is the variable; `minsup=20000` and a 32 MB budget where those are held fixed. Each table is timed in its own run, and on this pass they agree closely: the 14-dimension in-memory cube is timed three separate times and comes back 32.6s, 32.5s and 32.2s, within 1%. Cell counts and partition counts are deterministic and identical everywhere they appear.

**minsup vs runtime.** Lowering `minsup` from 40,000 to 8,000 — a factor of 5 — grows the cube from 3,232 to 20,429 cells, a factor of 6.3, but runtime only goes from 8.4s to 15.8s, a factor of 1.9 (16.2s to 32.9s paged). Runtime grows far more slowly than output size because BUC's cost is dominated by partitioning the large partitions near the root, and those are partitioned at any `minsup`. Lowering the threshold mostly admits extra small partitions deep in the tree, which are cheap. This is also why the pruning counter matters: the 56% of partitions cut off at `minsup=20000` are mostly cheap ones, so pruning buys less time than it buys cells.

**Allotted memory vs runtime.** Runtime is essentially flat from 32 MB to 8 MB (25.8s, 25.7s, 26.0s), rises 10% at 4 MB (28.6s), then climbs to 40.2s at 2 MB — 1.6x the 32 MB figure. At 16 MB the table still just fits — 299,285 rows against a 299,593-row budget — so nothing spills. At 8 MB, 709 MB is written to disk yet runtime rises under 1%, because the spilling is sequential and overlaps with work that has to happen anyway. The cost only bites once partitions are re-spilled at many levels of the recursion: halving the budget roughly quadruples the volume written (709 MB -> 2,954 MB -> 11,524 MB), and by 2 MB that dominates. The knee is between 4 MB and 2 MB, two halvings past the point where spilling starts, not at it.

Worth noting separately: the paged version costs about 2.1x the in-memory one even at 32 MB with zero spills (25.8s against 12.2s). That gap is not I/O. It is that `rec_mem` sorts 56-byte records while `buc()` sorts 8-byte indices into the original matrix, so the paged version moves seven times as much data per partition. Paging has a price before a single byte is written.

**Runtime vs number of dimensions.** On a log axis this is close to a straight line, so cost is exponential in dimension count. From 4 to 14 dimensions the cube grows from 29 to 32,468 cells and runtime from 0.2s to 32.5s in memory (0.3s to 77.8s paged). Each pair of dimensions added multiplies cells by roughly 4x and runtime by roughly 3x. Runtime tracks cells emitted rather than the size of the lattice: the lattice is 2^14 = 16,384 subsets, but `minsup` prunes most of them before they are ever built, so the practical cost is set by how much of the cube survives the threshold, not by how much of it exists.

## Optimization technique

### Dimension reordering by descending cardinality

**What it is.** `buc()` visits dimensions left to right at every recursion level and prunes a whole subtree the moment a partition falls below `minsup`, so the order the dimensions are handed to it decides how early that pruning happens.

- A **high-cardinality** dimension splits a partition into many small pieces — `education` has 17 values. Most of those pieces are already under `minsup`, so they are pruned immediately, one level up, before anything below them is ever sorted or partitioned.
- A **low-cardinality** dimension barely splits anything — `sex`, `year` and `income` have 2 values each. Each child still holds most of the rows, almost nothing is pruned, and the recursion carries the same rows one level deeper at full cost.

Visiting high-cardinality dimensions first therefore front-loads the pruning. This is the ordering heuristic from Beyer & Ramakrishnan's original BUC paper, and one of the options the brief lists.

**How it is implemented.** `buc_reordered()` does not touch the recursion. It permutes the matrix columns into descending-cardinality order, calls the unmodified `buc()`, then permutes each returned cell back into the caller's dimension order. It is a drop-in replacement, so the baseline and the optimized version can be benchmarked on exactly the same input with nothing else differing. At 14 dimensions the visit order becomes `education` (17), `hispanic_origin` (10), `class_of_worker` (9), `employment_status` (8), `household_summary` (8), `marital_status` (7), `tax_filer_status` (6), `race` (5), `citizenship` (5), `veterans_benefits` (3), `own_business_self_employed` (3), `sex` (2), `year` (2), `income` (2). `sex`, which the original dimension list happened to put first, moves to twelfth.

**Correctness.** Asserted cell for cell against the baseline: both produce the same 32,468 cells with the same counts at `minsup=20000`.

![BUC optimization benchmark](buc_optimization.png)

**Benchmark, runtime vs dimensions, `minsup=20000`:**

| dims | cells | baseline s | optimized s | speedup | baseline partitions | optimized partitions | partitions avoided |
|---|---|---|---|---|---|---|---|
| 4 | 29 | 0.15 | 0.13 | 1.18x | 200 | 76 | 62% |
| 6 | 184 | 0.72 | 0.43 | 1.68x | 1,245 | 575 | 54% |
| 8 | 697 | 2.03 | 1.36 | 1.49x | 4,357 | 2,308 | 47% |
| 10 | 2,484 | 5.89 | 4.10 | 1.44x | 14,918 | 7,910 | 47% |
| 12 | 9,621 | 12.10 | 11.91 | 1.02x | 30,821 | 21,354 | 31% |
| 14 | 32,468 | 32.22 | 32.77 | 0.98x | 74,546 | 65,079 | 13% |

Mean speedup across the sweep: **1.30x**.

**Benchmark, runtime vs `minsup`, 12 dimensions:**

| minsup | cells | baseline s | optimized s | speedup |
|---|---|---|---|---|
| 40,000 | 3,232 | 8.32 | 9.72 | 0.86x |
| 25,000 | 7,496 | 11.06 | 11.24 | 0.98x |
| 15,000 | 11,896 | 13.16 | 12.83 | 1.03x |
| 8,000 | 20,429 | 15.60 | 15.33 | 1.02x |

**Analysis.** At the level of algorithmic work the optimization does exactly what it claims: partition counts fall at every single dimension count, from 62% fewer at 4 dimensions to 13% fewer at 14. The runtime payoff is not uniform, though. It peaks in the middle of the range — 1.68x at 6 dimensions, about 1.45x at 8 and 10 — then decays to a wash at 12 and 14, and the `minsup` sweep at 12 dimensions is flat to slightly negative (0.86x at `minsup=40,000`).

Three things explain the decay:

1. **Reordering does not change how many cells are emitted.** Both versions emit 32,468 cells at 14 dimensions, and each emit costs a `rec()` call, a tuple build and a list append in Python. At 14 dimensions that is 32,468 emits against 65,079 partitions — roughly one emit per two partitions — so per-cell overhead is comparable to the partitioning being saved.
2. **The partitions it avoids are the cheap ones.** Pruning removes small, deep partitions; the expensive near-root partitions over hundreds of thousands of rows are performed by both versions whatever the order. A 13% drop in partition *count* is a much smaller drop in rows actually sorted.
3. **Reordering is not free.** `np.ascontiguousarray(matrix[:, order])` copies the whole matrix up front, and every output cell is remapped back at the end — a fixed cost paid in full even when there is little to win. That is why the worst result is at `minsup=40,000`, where the cube is only 3,232 cells and the run is short enough for the fixed cost to show.

So the honest summary is a real mid-range win rather than a uniform one: 1.45-1.7x where the dimension count is high enough for early pruning to matter but low enough that per-cell overhead does not dominate, and neutral at both extremes. The pruning is genuine at every point; what caps the payoff is Python's per-cell cost, not the heuristic.

**Not applied to the paged version.** `buc_reordered()` wraps `buc()` only. The same permutation would apply unchanged to `buc_paged()` and should help it more there, since a pruned partition also saves streaming passes and spill writes rather than just sorting — but that is not benchmarked here.

## Comparison of BUC and AOI

**Purpose.** BUC materialises every aggregate that clears a support threshold, so that questions can be asked afterwards. AOI compresses one class into a small generalized relation, answering a question posed in advance: what does this class look like, and what separates it from the other one. BUC is built for a user who does not yet know what they want to slice by; AOI is built for a user who has a labelled class and wants it described.

**Insights.** BUC finds where counts concentrate across every subset of dimensions, and it is class-agnostic — `income` is just one more dimension in the 14. AOI produces ranked rules with weights attached: it told us that college-educated married employed full-year men aged 25-44 in services are 10.91% of high earners (characteristic), and separately that the goods-producing 45-64 tuple is 66.70% high earners against a 6.20% base rate (discriminant). BUC would contain both of those facts somewhere among 32,468 cells, but it would not rank them or tell you which mattered.

**Efficiency.** Their costs scale against different things:

| attributes / dimensions | AOI tuples | AOI seconds | BUC cells | BUC seconds | ratio |
|---|---|---|---|---|---|
| 4 | 427 | 0.97 | 29 | 0.14 | 0.1 |
| 6 | 478 | 1.20 | 184 | 0.70 | 0.6 |
| 8 | 330 | 1.49 | 697 | 1.99 | 1.3 |
| 10 | 330 | 1.55 | 2,484 | 5.95 | 3.8 |
| 12 | 330 | 1.63 | 9,621 | 12.07 | 7.4 |

AOI flattens in both output and runtime. Past 8 attributes it produces 330 tuples and costs about 1.5-1.6s however many more attributes are added, because the thresholds bound the relation and each extra attribute is generalized or removed after a single distinct-count pass. BUC grows with the lattice instead: 0.14s to 12.07s across the same range, and 32.5s at 14 dimensions — an 86x spread against AOI's 1.7x. BUC is faster up to 6 attributes, the crossover falls between 6 and 8, and past it AOI wins by a margin that widens to 7.4x at 12. Below the crossover BUC wins because AOI pays a fixed cost to scan and generalize both classes regardless of how little there is to do. These are one-to-twelve-second measurements, so the small end is indicative rather than precise.

**Interpretability.** AOI's output is the finished answer — 330 tuples in Run A, or 24 in Run B, each with a t-weight and a d-weight, readable as rules without further processing. BUC's 32,468 cells are raw material; nothing ranks them, nothing marks which are surprising, and the apex cell and the deepest cells sit in the same undifferentiated list. Getting a rule out of BUC means writing the analysis that AOI already performed.

**When to prefer which.** BUC when the questions are not known in advance and the same cube will be sliced many ways, when no class label exists, or when exact counts for arbitrary combinations are needed — its output is a queryable structure. AOI when there is a class label and the goal is a compact description, when the audience needs rules rather than cells, or when the attribute count is high enough that the cube would be unusable. They are complementary rather than competing: AOI's hierarchies are the same roll-up structure a cube would use, and the natural combination is to use AOI's generalized levels as BUC's dimensions, cubing at a level where the cells are already meaningful.
