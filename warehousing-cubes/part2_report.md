# Data Analytics I, Assignment 2, Part 2

U.S. census survey data, 299,285 rows and 42 columns. The class label is `income`, split 280,717 `<=50K` to 18,568 `>50K`, so the target class is 6.20% of the data. `instance_weight` is a sampling weight, excluded from every dimension set. Code is in `Part2.ipynb`; hierarchies in `concept_hierarchies.json`.

## Attribute-oriented induction

### Concept hierarchies

Seven attributes have authored hierarchies, two levels deep, stored as data rather than hard-coded:

| attribute | levels | cardinalities |
|---|---|---|
| age | age -> age_group -> age_broad | 91 -> 7 -> 4 |
| education | education -> education_group -> education_broad | 17 -> 7 -> 3 |
| marital_status | marital_status -> marital_group -> marital_broad | 7 -> 4 -> 2 |
| class_of_worker | class_of_worker -> worker_sector -> worker_broad | 9 -> 5 -> 2 |
| occupation_code_major | occupation_code_major -> occupation_class -> occupation_broad | 15 -> 7 -> 5 |
| industry_code_major | industry_code_major -> industry_sector -> industry_broad | 24 -> 11 -> 4 |
| weeks_worked_in_year | weeks_worked_in_year -> weeks_group -> weeks_broad | 53 -> 6 -> 3 |

Categorical levels are child -> parent maps; numeric levels (`age`, `weeks_worked_in_year`) are inclusive bins. An uncovered value raises rather than silently passing through, so a gap shows up immediately.

The dataset ships four detailed/summary column pairs. Each is turned into a hierarchy derived from the data, and `generalize()` must reproduce the summary column exactly — a check against hierarchies nobody wrote:

| pair | rows reproduced |
|---|---|
| industry_code_detailed -> industry_code_major | 299,285 of 299,285 |
| occupation_code_detailed -> occupation_code_major | 299,285 of 299,285 |
| household_family_status -> household_summary | 299,006 of 299,285 |
| state_prev_residence -> region_prev_residence | 297,311 of 299,285 |

The two shortfalls are not errors: some child values have several parents and so are not hierarchy members at all — `In group quarters` appears under 7 household summaries (279 rows), `?` and `Abroad` each under 2 regions (1,974 rows). These are held out and reported rather than forced into a single parent.

### The algorithm

`attribute_oriented_induction()` takes the target-class rows and applies the two standard operations: an attribute whose distinct count exceeds `attr_threshold` is generalized one level, or removed if already at the top of its hierarchy. Then, while the relation exceeds `table_threshold`, the highest-cardinality attribute is climbed again or removed. t-weight is a tuple's share of the target class; d-weight is `n_target / (n_target + n_contrast)`.

### Run A: generalize as far as the hierarchies allow

12 attributes, `attr_threshold=8`, `table_threshold=500`. `country_birth_father` goes first (43 values, no hierarchy); `tax_filer_status`, `race`, `occupation_code_major` and `citizenship` follow, all at the top of their hierarchies with the relation still too large. Seven survive as a 330-tuple relation over `education_broad`, `age_broad`, `marital_broad`, `worker_broad`, `industry_broad`, `weeks_broad`, `sex`. t-weights sum to 1.000000.

The two strongest characteristic rules describe the same person a decade apart:

```
income(X) = ">50K"  =>  education_broad = "College degree or higher" AND age_broad = "Prime working age 25-44"
                        AND marital_broad = "Married" AND worker_broad = "Employed"
                        AND industry_broad = "Service producing" AND weeks_broad = "Full year"
                        AND sex = "Male"        [t-weight: 10.91%]

    ... same conditions with age_broad = "Older working age 45-64"    [t-weight: 10.88%]
```

Those two tuples cover 21.8% of everyone over $50K, and all of the top five are married, employed, full year and male — which says more about who the survey counts as a high earner than about what causes the income.

Discriminant rules rank differently, because a common tuple is not a distinctive one:

```
education_broad = "College degree or higher" AND age_broad = "Older working age 45-64" AND marital_broad = "Married"
AND worker_broad = "Employed" AND industry_broad = "Goods producing" AND weeks_broad = "Full year" AND sex = "Male"
    =>  income(X) = ">50K"        [d-weight: 66.70%, n=779]
```

That is a 10.8x lift on a 6.20% base rate. The top discriminant tuple is *goods producing*, absent from the characteristic top five: a small group (779 target rows against 389 contrast) that is nonetheless mostly high earners, where the service-producing tuples are larger but more mixed. Characteristic rules find the typical, discriminant rules the distinctive, and here they disagree.

### Run B: a tight relation-size threshold

`table_threshold=60` forces four more removals, leaving 24 tuples over `education_broad`, `marital_broad`, `worker_broad`, `sex` — small enough to read whole. College-educated married employed men are 38.1% of the target class at 48.4% d-weight; women with no high school diploma, not married and not employed, sit at 0.03%. Four attributes spanning a factor of roughly 1,600 in d-weight is the point of the exercise: aggressive generalization loses detail, but the surviving contrast is still strong.

## BUC implementation

14 dimensions, cardinalities `[2, 5, 5, 10, 17, 7, 9, 8, 6, 8, 3, 3, 2, 2]`, a full cube of 139,676,866,560 cells. Values are encoded to integer codes once up front, so the computation works on an `int32` matrix and never touches strings.

### In-memory

`buc(matrix, cardinalities, minsup, measure=None)` is the textbook recursion: write the aggregate for the current cell, then for each remaining dimension partition the row set by that dimension (`bincount` plus a stable `argsort`) and recurse into each partition clearing `minsup`. Partitions are index arrays into the original matrix, so no row data is copied. The measure defaults to `COUNT(*)`; given a measure column the aggregate is its sum.

At `minsup=20000` this yields 32,468 cells from 74,546 partitions, with 42,079 pruned before recursion — 56% of the work cut off by the monotonicity of count. 32,468 cells out of 1.4e11 is what makes it an iceberg cube rather than a full one.

### Out-of-memory

`buc_paged(matrix, cardinalities, minsup, memory_bytes, spill_dir, measure=None)` takes the budget as a parameter and never holds more than that in one resident partition. Rows become fixed-width records of codes plus measure (64 bytes at 14 dimensions), so a partition's size on disk follows from its count.

If the table fits the budget it runs resident. Otherwise the root is spilled to `rec_disk`, which per dimension makes one streaming pass for per-code counts and sums, prunes codes below `minsup`, then a second pass buffering the children that fit the budget (smallest-first, maximising how many stay resident) and spilling the rest. Children are recursed in turn: buffered ones in memory, spilled ones read back whole if they now fit or recursed on disk if not. Each spill file is deleted as its subtree finishes, so disk use is bounded by the live path — every run below ends with zero leftover files.

| budget | cells | same as in-memory | seconds | spills | MB written | peak resident | stream passes | disk nodes | leftover files |
|---|---|---|---|---|---|---|---|---|---|
| 32 MB | 32,468 | True | 80.0 | 0 | 0 | 19.2 MB | 0 | 0 | 0 |
| 8 MB | 32,468 | True | 81.4 | 234 | 1,976 | 8.4 MB | 544 | 113 | 0 |

The dataset is 19.2 MB as records, so 32 MB runs fully resident and 8 MB forces the spill path.

`peak_resident_MB` measures the largest single resident partition, not total live bytes: `rec_mem` holds a sorted copy per recursion level, and `rec_disk` holds up to a full budget of buffered children before `np.concatenate` briefly doubles one. The budget bounds any single partition, not the sum live at one instant.

### Verification

Both versions are checked against `GROUP BY CUBE (...) HAVING COUNT(*) >= minsup` in DuckDB. DuckDB materialises every group before `HAVING` filters and runs out of memory on all 14 dimensions, so the checks use smaller dimension sets at low `minsup`, with the paged version at a 1 MB budget — far below the 8-11 MB these tables occupy, so every check takes the spill path.

```
MATCH in-memory   6 dims, minsup=5000   BUC=474    DuckDB=474
MATCH in-memory   5 dims, minsup=1000   BUC=787    DuckDB=787
MATCH in-memory   7 dims, minsup=200    BUC=13558  DuckDB=13558
MATCH paged       6 dims, minsup=5000   BUC=474    DuckDB=474     (169 spills, 158 disk nodes)
MATCH paged       5 dims, minsup=1000   BUC=787    DuckDB=787     (89 spills, 55 disk nodes)
MATCH paged       7 dims, minsup=200    BUC=13558  DuckDB=13558   (364 spills, 274 disk nodes)
```

The two also agree on all 32,468 cells at 14 dimensions through the shared `iceberg_cube()` entry point. That comparison is `same_cube()` rather than `==`: cells and counts must match exactly, but the measure is compared within a relative tolerance, since `buc()` sums in row order and `buc_paged()` in partition order and float addition is not associative.

### A non-count measure

`instance_weight` is the CPS sampling weight, the people each record stands for, so passing it as the measure turns each cell into the population it represents rather than the rows it holds:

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

Swapping the measure changes the aggregate and nothing else: the same 32,468 cells with the same counts, asserted cell for cell. It is also the only run where `same_cube()`'s tolerance does any work — 112 cells differ in the last bits, worst case 1.4e-14, which is float non-associativity rather than disagreement.

The apex is about twice the mid-90s US population, because the file pools two survey years and a weighted total across the whole file therefore double-counts. A count-only cube hides that entirely, and it is why `year` earns its place as a dimension.

## Performance analysis

![BUC performance](buc_performance.png)

Twelve dimensions throughout except where dimension count is the variable; `minsup=20000` and a 32 MB budget where fixed. Each table is timed in its own run but they agree closely — the 14-dimension in-memory cube is timed three separate times and returns 32.6s, 32.5s and 32.2s. Cell counts and partition counts are deterministic and identical everywhere they appear.

**minsup vs runtime.** Lowering `minsup` from 40,000 to 8,000, a factor of 5, grows the cube 6.3x from 3,232 to 20,429 cells but runtime only 1.9x, 8.4s to 15.8s (16.2s to 32.9s paged). Cost is dominated by the large partitions near the root, which are partitioned at any `minsup`; a lower threshold mostly admits extra small, cheap partitions deep in the tree. That is also why the 56% of partitions pruned at `minsup=20000` buy less time than they buy cells.

**Allotted memory vs runtime.** Flat from 32 MB to 8 MB (25.8s, 25.7s, 26.0s), 10% slower at 4 MB (28.6s), then 40.2s at 2 MB — 1.6x the 32 MB figure. At 16 MB the table still just fits, 299,285 rows against a 299,593-row budget, so nothing spills. At 8 MB, 709 MB is written yet runtime rises under 1%: spilling is sequential and overlaps with work that has to happen anyway. The cost bites only once partitions are re-spilled at many levels, and halving the budget roughly quadruples the volume written (709 -> 2,954 -> 11,524 MB). The knee is between 4 MB and 2 MB, two halvings past where spilling starts.

Separately, the paged version costs 2.1x the in-memory one even at 32 MB with zero spills (25.8s against 12.2s). That gap is not I/O: `rec_mem` sorts 56-byte records while `buc()` sorts 8-byte indices into the original matrix, so it moves seven times as much data per partition. Paging has a price before a byte is written.

**Runtime vs number of dimensions.** Close to a straight line on a log axis, so cost is exponential in dimension count. From 4 to 14 dimensions the cube grows from 29 to 32,468 cells and runtime from 0.2s to 32.5s in memory (0.3s to 77.8s paged), each added pair multiplying cells by roughly 4x and runtime by roughly 3x. Runtime tracks cells emitted rather than lattice size: of the 2^14 = 16,384 subsets, `minsup` prunes most before they are ever built.

## Optimization technique

### Dimension reordering by descending cardinality

**What and why.** `buc()` visits dimensions left to right and prunes a subtree the moment a partition falls below `minsup`, so dimension order decides how early pruning happens. A high-cardinality dimension (`education`, 17 values) shatters a partition into many small pieces, most already under `minsup` and pruned before anything below them is sorted. A low-cardinality one (`sex`, `year`, `income`, 2 values each) barely splits at all: each child keeps most of the rows, nothing is pruned, and the recursion carries the same rows one level deeper at full cost. Visiting high-cardinality dimensions first front-loads the pruning — the heuristic from Beyer & Ramakrishnan's original BUC paper, and one of the options the brief lists.

**Implementation.** `buc_reordered()` does not touch the recursion: it permutes the matrix columns into descending-cardinality order, calls the unmodified `buc()`, then permutes each returned cell back — a drop-in replacement, so baseline and optimized run on identical input. At 14 dimensions the visit order becomes `education` (17), `hispanic_origin` (10), `class_of_worker` (9), `employment_status` (8), `household_summary` (8), `marital_status` (7), `tax_filer_status` (6), `race` (5), `citizenship` (5), `veterans_benefits` (3), `own_business_self_employed` (3), `sex` (2), `year` (2), `income` (2); `sex`, first in the original list, moves to twelfth. Correctness is asserted cell for cell — the same 32,468 cells with the same counts.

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

**Analysis.** The algorithmic win is real and universal: partition counts fall at every dimension count, from 62% fewer at 4 dimensions to 13% at 14. The runtime payoff is not. It peaks mid-range — 1.68x at 6 dimensions, about 1.45x at 8 and 10 — then decays to a wash at 12 and 14, and the `minsup` sweep is flat to slightly negative (0.86x at `minsup=40,000`). Three things explain the decay:

1. **Cell count is unchanged.** Both versions emit 32,468 cells at 14 dimensions, each costing a `rec()` call, a tuple build and a list append — one emit per two partitions, so per-cell overhead is comparable to the partitioning being saved.
2. **The avoided partitions are the cheap ones.** Pruning removes small, deep partitions; the expensive near-root ones over hundreds of thousands of rows run either way, so a 13% drop in partition *count* is a far smaller drop in rows actually sorted.
3. **Reordering is not free.** `np.ascontiguousarray(matrix[:, order])` copies the whole matrix and every output cell is remapped back — fixed costs paid even when there is little to win. Hence the worst result at `minsup=40,000`, where the cube is only 3,232 cells and the run is too short to amortise them.

So it is a real mid-range win rather than a uniform one: 1.45-1.7x where the dimension count is high enough for early pruning to matter but low enough that per-cell overhead does not dominate, neutral at both extremes. What caps the payoff is Python's per-cell cost, not the heuristic. The same permutation would apply unchanged to `buc_paged()` and should help more there, since a pruned partition also saves streaming passes and spill writes — but that is not benchmarked here.

## Comparison of BUC and AOI

**Purpose.** BUC materialises every aggregate clearing a support threshold so questions can be asked afterwards; AOI compresses one class into a small generalized relation, answering a question posed in advance. BUC suits a user who does not yet know what to slice by, AOI one who has a labelled class and wants it described.

**Insights.** BUC finds where counts concentrate across every subset of dimensions and is class-agnostic — `income` is just one more dimension in the 14. AOI produces ranked rules with weights: college-educated married employed full-year men aged 25-44 in services are 10.91% of high earners (characteristic), while the goods-producing 45-64 tuple is 66.70% high earners against a 6.20% base rate (discriminant). BUC holds both facts somewhere among 32,468 cells but ranks neither.

**Efficiency.** Their costs scale against different things:

| attributes / dimensions | AOI tuples | AOI seconds | BUC cells | BUC seconds | ratio |
|---|---|---|---|---|---|
| 4 | 427 | 0.97 | 29 | 0.14 | 0.1 |
| 6 | 478 | 1.20 | 184 | 0.70 | 0.6 |
| 8 | 330 | 1.49 | 697 | 1.99 | 1.3 |
| 10 | 330 | 1.55 | 2,484 | 5.95 | 3.8 |
| 12 | 330 | 1.63 | 9,621 | 12.07 | 7.4 |

AOI flattens in both output and runtime: past 8 attributes it produces 330 tuples and costs about 1.5-1.6s however many more are added, because the thresholds bound the relation and each extra attribute is generalized or removed after a single distinct-count pass. BUC grows with the lattice instead — 0.14s to 12.07s across the same range, 32.5s at 14 dimensions, an 86x spread against AOI's 1.7x. BUC is faster up to 6 attributes, the crossover falls between 6 and 8, and past it AOI's margin widens to 7.4x at 12; below it BUC wins because AOI pays a fixed cost to scan and generalize both classes regardless of how little there is to do. These are one-to-twelve-second measurements, so the small end is indicative rather than precise.

**Interpretability.** AOI's output is the finished answer — 330 tuples in Run A, 24 in Run B, each with a t-weight and a d-weight, readable as rules without further processing. BUC's 32,468 cells are raw material: nothing ranks them or marks which are surprising, and the apex and the deepest cells sit in one undifferentiated list. Getting a rule out of BUC means writing the analysis AOI already performed.

**When to prefer which.** BUC when the questions are not known in advance and the cube will be sliced many ways, when no class label exists, or when exact counts for arbitrary combinations are needed — its output is a queryable structure. AOI when there is a class label and the goal is a compact description, when the audience needs rules rather than cells, or when the attribute count would make the cube unusable. They are complementary rather than competing: AOI's hierarchies are the same roll-up structure a cube would use, and the natural combination is to cube at AOI's generalized levels, where the cells are already meaningful.
