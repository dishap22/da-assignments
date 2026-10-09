#set document(title: "Assignment 3: Association Rule Mining for Market Basket Analysis")
#set page(paper: "a4", margin: (x: 2.2cm, y: 2.2cm), numbering: "1")
#set text(font: "Arial", size: 10.5pt)
#set par(justify: true, leading: 0.62em)
#set heading(numbering: "1.1")
#show heading.where(level: 1): it => block(above: 1.4em, below: 0.8em, text(size: 15pt, weight: "regular", it))
#show heading.where(level: 2): it => block(above: 1.2em, below: 0.7em, text(size: 12pt, weight: "regular", fill: rgb("#444"), it))
#show raw: set text(font: "Consolas", size: 9.5pt)
#set table(stroke: 0.5pt + rgb("#999"), inset: 5pt)
#show table.cell.where(y: 0): set text(weight: "bold")
#show table: set par(justify: false)
#show table: it => block(breakable: false, it)
#show figure.caption: set text(size: 9pt)

#align(center)[
  #text(size: 17pt)[Assignment 3: Association Rule Mining for Market Basket Analysis] \
  #v(0.2em)
  #text(size: 11pt)[Team 7 · Data Analytics 1]
]

#v(0.6em)
All code is in `7_recommender.ipynb`. The two rule lists are in `7_top100RulesBySup.txt` and `7_top100RulesByConf.txt`. Every number below is produced by the notebook (random seed 42).

*Dataset:* MovieLens ratings, 100,836 ratings from 610 users over 9,724 movies (`ratings.csv`), with titles from `movies.csv`.

= Part A: Data Preprocessing

== Filtering and binarization
- *Binarization.* A rating of 3.0 or more counts as a "liked" movie. 81,763 of 100,836 ratings (81.1%) are kept. One user has no rating ≥ 3 and disappears at this step (609 users remain).
- *Low-activity users.* Users with fewer than 5 liked movies are removed. Liked movies are counted as _unique_ movieIds per user, so duplicate rows cannot push a user over the limit. This removes 1 more user (4 liked movies), leaving *608 users, 81,759 interactions and 8,452 movies*.

== Transactional dataset
Each user becomes one transaction: the list of unique movieIds they liked. Duplicates are removed while keeping order, and the list is sorted by rating timestamp. Mining treats each transaction as a set, so this order has no effect on Part B. It only decides which movies form the input half in Part C (@evallogic).

#table(
  columns: (auto, auto, auto, auto, auto, auto),
  align: center,
  [transactions], [min], [median], [mean], [75th pct.], [max],
  [608], [10], [61.5], [134.5], [146.5], [2,117],
)

== Train/test split
The 608 user IDs are shuffled with a fixed seed. The first 80% form the training set (*486 users*) and the remaining 20% the test set (*122 users*). Splitting by user means that no test user's history is used when mining the rules.

= Part B: Association Rule Mining

== Choice of algorithm: FP-growth
Apriori and FP-growth find exactly the same frequent itemsets, so the choice depends only on cost. Apriori works level by level. To find itemsets of length _k_ it generates every candidate of that length from the frequent itemsets of length _k_ − 1, then scans all transactions to count them. FP-growth scans the data twice to build a prefix tree (the FP-tree), then mines it recursively without generating any candidates.

Apriori is weakest on data with long transactions and long frequent patterns. The table and Figure 1 below show that this dataset has both:

#align(center, table(
    columns: (auto, auto),
    align: (left, right),
    [Metric (training set, minsup = 0.10)], [Value],
    [Users (transactions)], [486],
    [Movies liked per user (median / max)], [63 / 2,117],
    [Movies that pass minsup], [255 of 7,990 (3.2%)],
    [Of those, liked by a typical user (median)], [29 (11%)],
    [Candidate pairs Apriori must count in pass 2], [32,385],
))

#figure(image("figures/dataset_profile.png", width: 100%),
  caption: [Left: liked movies per user (log scale). Right: support of every movie, ordered by popularity. Only the top few hundred movies clear minsup = 0.10.])

- *Baskets are long.* The median training user has liked 63 movies and the heaviest 2,117. Every Apriori pass has to check each candidate against these baskets.
- *Only a small core of movies matters.* Just 255 movies (3.2%) clear minsup = 0.10 (Figure 1, right). All the other movies can never appear in a rule.
- *That core is dense.* The typical user has liked 29 of these 255 movies (11%), so many movies are liked together and the frequent itemsets get long: up to 7 movies at minsup = 0.10, and longer at lower thresholds. Apriori needs one full scan per itemset length and must first confirm that all subsets of an itemset are frequent. In its second pass alone it would count 32,385 candidate pairs.
- *The threshold sweep needs low minsup.* The cost of Apriori grows fastest exactly where the sweep needs to go (minsup down to 0.07, 516,843 itemsets).

FP-growth reads the data twice regardless of pattern length and never builds candidate sets, so it is the better fit. The trade-off is that it is more complex to implement, and the FP-tree adds pointer overhead that does not pay off when transactions are short and sparse. That is not the case here.

== Implementation
Both steps are written from scratch in Python. No mining library is used.

*FP-tree (`build_fp_tree`).* The first pass counts every item and keeps those with count ≥ minsup × N. Items are ranked by descending frequency, with ties broken by movieId. The second pass inserts each transaction's frequent items in rank order as a path from the root, so users who liked the same popular movies share a prefix. A header table maps each item to the list of tree nodes that hold it. The function takes weighted transactions (items, count), so the same function also builds conditional trees.

*Mining (`fp_growth`).* Items are processed from least to most frequent. For each item, its support is recorded with the current suffix. Its conditional pattern base is then collected: the path above each of its nodes, weighted by that node's count. The algorithm recurses on the conditional FP-tree built from this base. Supports are returned as fractions of the 486 training users.

*Rule generation (`generate_rules`).* The assignment asks for rules {A} → Y with a single movie A. For every frequent itemset S with |S| ≥ 2 and every a ∈ S, the code builds the rule {a} → S \\ {a} with:

#align(center)[support = sup(S), #h(1.5em) confidence = sup(S) / sup({a}), #h(1.5em) lift = confidence / sup(S \\ {a})]

Every subset of a frequent itemset is itself frequent, so both lookups are always available and no extra counting is needed. Generating only single-antecedent rules creates |S| rules per itemset instead of the 2#super[|S|] − 2 that a general rule generator would produce.

== Threshold experiments <thresholds>
FP-growth was run once for each minsup in {0.30, 0.25, 0.20, 0.15, 0.12, 0.10, 0.09, 0.08, 0.07}. Because confidence does not depend on minsup, the rules for every minconf in {0.1, …, 0.9} were counted from the same run.

#figure(image("figures/threshold_sweep.png", width: 100%),
  caption: [(a) frequent itemsets and FP-growth runtime vs minsup; (b) number of rules vs minconf for each minsup; (c) rule counts over the full grid; (d) number of distinct movies that can trigger a rule.])

- *(a) The number of itemsets explodes below minsup = 0.10.* It goes from 23 at 0.30 to 21,026 at 0.10, then roughly triples with every 0.01 drop: 53,987 at 0.09, 169,506 at 0.08 and 516,843 at 0.07 (7.7 s). The suggested range reaches down to 0.01. With the count still multiplying at every step, values in that region are not feasible. 0.10 is the knee of the curve.
- *(b, c) Low minconf mostly adds weak rules.* At minsup = 0.10, minconf 0.1 gives 74,986 rules, 0.3 gives 50,080 and 0.5 gives 9,281. Below 0.5 the extra rules are ones that are wrong more often than right. Above 0.7 too few rules remain (961 at 0.7, 11 at 0.9).
- *(d) Coverage depends on minsup, not minconf.* The number of distinct antecedent movies is almost identical for minconf 0.3, 0.5 and 0.7. Lowering minsup is the only way to let more movies trigger a recommendation.

*Final choice: minsup = 0.10, minconf = 0.5.* This yields *21,026 frequent itemsets and 9,281 rules* over 194 distinct antecedent movies, mined in under a second. Confidence ranges from 0.50 to 0.98 (mean 0.59). Lift ranges from 1.03 to 5.64 (mean 2.73), so every rule links movies that are liked together more often than chance. Consequents contain 1 to 6 movies:

#table(
  columns: 7,
  align: center,
  [consequent size], [1], [2], [3], [4], [5], [6],
  [rules], [2,893], [3,953], [1,914], [476], [44], [1],
)

The rules with the highest lift are easy to interpret. _Kill Bill: Vol. 2_ → {_Kill Bill: Vol. 1_, _The Incredibles_} (lift 5.64), the first two _Harry Potter_ films with _Forrest Gump_ (5.53), and _Indiana Jones and the Temple of Doom_ → {_Raiders of the Lost Ark_, _Last Crusade_, _Ghostbusters_} (5.38). @threshcheck checks this choice against recommendation quality.

= Part C: Recommendation and Evaluation

== Top-100 rule lists
Rules are sorted by support (ties broken by confidence, then lift) and by confidence (ties broken by support, then lift), and the top 100 of each are saved to the two `.txt` files. The tie-breaks matter: 12 rules share the support value at the cut-off, and the secondary keys decide deterministically which 10 of them are included.

#table(
  columns: (auto, auto, auto),
  align: (left, center, center),
  [list], [support range], [confidence range],
  [top 100 by support], [0.226 – 0.364], [0.502 – 0.876],
  [top 100 by confidence], [0.101 – 0.292], [0.831 – 0.982],
)

The two lists describe different things:
- *By support:* pairs of the most-liked blockbusters, e.g. _Shawshank Redemption_ → _Forrest Gump_ (support 0.364, confidence 0.71, lift 1.35). They are common but only moderately predictive.
- *By confidence:* mostly sequel → original rules, e.g. _The Dark Knight Rises_ → _The Dark Knight_ (0.98), _The Godfather: Part II_ → _The Godfather_ (0.96) and _Back to the Future Part II_ → _Back to the Future_ (0.95). Someone who liked a sequel almost always liked the original, even when few users watched the sequel.

*10 rules appear in both lists:*

#table(
  columns: (1fr, auto, auto, auto),
  align: (left, center, center, center),
  [rule], [support], [confidence], [lift],
  [{Star Wars: Ep. V – The Empire Strikes Back} → {Star Wars: Ep. IV – A New Hope}], [0.276], [0.876], [2.33],
  [{LOTR: The Two Towers} → {LOTR: The Fellowship of the Ring}], [0.243], [0.874], [3.08],
  [{LOTR: The Two Towers} → {LOTR: The Return of the King}], [0.241], [0.867], [3.07],
  [{Star Wars: Ep. VI – Return of the Jedi} → {Star Wars: Ep. IV – A New Hope}], [0.259], [0.863], [2.29],
  [{LOTR: The Return of the King} → {LOTR: The Fellowship of the Ring}], [0.243], [0.861], [3.03],
  [{LOTR: The Fellowship of the Ring} → {LOTR: The Return of the King}], [0.243], [0.855], [3.03],
  [{LOTR: The Fellowship of the Ring} → {LOTR: The Two Towers}], [0.243], [0.855], [3.08],
  [{LOTR: The Return of the King} → {LOTR: The Two Towers}], [0.241], [0.854], [3.07],
  [{Jurassic Park} → {Forrest Gump}], [0.292], [0.835], [1.59],
  [{Apollo 13} → {Forrest Gump}], [0.247], [0.833], [1.59],
)

The overlap is the two big franchises, which are both popular and tightly linked: all six _Lord of the Rings_ pairings and two _Star Wars_ rules. The last two rules show a weakness of confidence. _Jurassic Park_ → _Forrest Gump_ is reliable mainly because _Forrest Gump_ is liked by over half of all users. Its lift of 1.59 is much lower than the franchise rules (2.3 – 3.1).

== Recommendation and evaluation logic <evallogic>
*Recommending.* The rules are indexed by antecedent. For a user's input movies, every rule {A} → Y with A in the input fires. Each movie in Y that the user has not already seen becomes a candidate. Candidates are ranked by the highest confidence of any rule that recommends them, which is the probability estimate of the most reliable supporting rule. Ties are broken by how many rules recommend the movie, then by movieId. The top _k_ candidates are returned.

*Splitting.* As clarified by the TAs, each test transaction is ordered by timestamp, so earlier likes are used to predict later ones. All 122 test users have more than one liked movie (the minimum is 14). The first ⌊n/2⌋ movies are the input and the remaining movies are the ground truth.

*Metrics.* For k = 1 … 10:
- precision\@k = hits / k. If fewer than k movies can be recommended, the missing slots count as misses.
- recall\@k = hits / |ground truth|.

Both are averaged over all 122 test users. Six users receive no recommendations because none of their input movies is among the 194 antecedents. They are kept in the averages with a score of 0.

*Reference points.* Two references help to interpret the numbers:
- A *popularity baseline* recommends the most-liked training movies that the user has not seen.
- The *maximum achievable recall* is min(k, |truth|) / |truth|, averaged over users. This is the best recall any recommender could reach with _k_ items.

== Average precision and recall
#figure(image("figures/metrics.png", width: 100%),
  caption: [Average precision\@k and recall\@k over the 122 test users, compared with the popularity baseline and the recall ceiling; right: precision vs recall as k grows.])

#table(
  columns: 6,
  align: center,
  [k], [precision], [recall], [popularity precision], [popularity recall], [max achievable recall],
  [1], [0.303], [0.010], [0.213], [0.005], [0.040],
  [2], [0.275], [0.016], [0.209], [0.012], [0.080],
  [3], [0.249], [0.022], [0.202], [0.017], [0.120],
  [4], [0.236], [0.028], [0.193], [0.021], [0.160],
  [5], [0.241], [0.035], [0.184], [0.026], [0.199],
  [6], [0.239], [0.041], [0.182], [0.031], [0.239],
  [7], [0.237], [0.048], [0.187], [0.036], [0.279],
  [8], [0.231], [0.053], [0.184], [0.040], [0.318],
  [9], [0.225], [0.058], [0.182], [0.045], [0.355],
  [10], [0.218], [0.061], [0.176], [0.049], [0.390],
)

- *Precision falls as k grows*, from 0.303 at k = 1 to 0.218 at k = 10. The first recommendation comes from the most confident rule, and later slots are filled by weaker ones. The curve is nearly flat between k = 4 and k = 7 (about 0.24), then declines slowly.
- *Recall rises steadily*, from 0.010 to 0.061, because every extra recommendation can only add hits.
- *The rules beat the popularity baseline at every k.* Precision is higher by 9 points at k = 1 and 4 points at k = 10, and recall is higher throughout. The rules therefore use what each user liked, rather than just recommending popular movies.
- *Low recall comes mostly from the task, not the model.* Test users have between 7 and 427 held-out movies, so 10 recommendations can never cover most of them. The ceiling at k = 10 is only 0.39.

== Sample analysis
Four test users were picked across the range of history lengths (5th, 35th, 65th and 95th percentile of input size among users who receive recommendations).

#figure(image("figures/sample_users.png", width: 100%),
  caption: [Precision\@k and recall\@k for four sample users; the dashed line is the average over all test users. Users 118 and 40 have identical precision curves (both hit at ranks 3 and 7), so the blue line is hidden behind the green one.])

#table(
  columns: 6,
  align: (center, center, center, center, center, center),
  [user], [input movies], [movies to predict], [hits in top 10], [precision\@10], [recall\@10],
  [118], [10], [10], [2 (ranks 3, 7)], [0.20], [0.200],
  [546], [24], [24], [0], [0.00], [0.000],
  [40], [47], [47], [2 (ranks 3, 7)], [0.20], [0.043],
  [560], [207], [207], [4 (ranks 2, 3, 5, 7)], [0.40], [0.019],
)

- *User 560 (long history)* gets the best precision, peaking at 0.67 at k = 3, because many of the 207 input movies are antecedents and many rules fire. Recall stays below 0.02, though, because 10 recommendations cannot cover 207 held-out movies.
- *User 118 (short history)* has the opposite profile. With the same 2 hits as user 40, recall reaches 0.20 because only 10 movies need to be predicted. This shows how strongly recall depends on how many movies a user has left to predict.
- *User 40 (typical)* tracks the average closely. Hits at ranks 3 and 7 (_The Fugitive_, _The Lion King_) are popular 90s films related to the input (_Apollo 13_, _True Lies_, _Batman_).
- *User 546 (niche taste)* gets 0 hits at every k. The input includes less common titles (_Prom Night IV_, _Mother Night_) that are not antecedents of any rule. Only the user's mainstream movies fire, and the recommendations are the generic blockbuster list.
- *Popularity bias.* _Forrest Gump_ is the first recommendation for three of the four users. Ranking by confidence favours consequents that almost everyone likes.

== Checking the thresholds against recommendation quality <threshcheck>
To confirm the Part B choice, the evaluation was repeated for 12 (minsup, minconf) pairs:

#table(
  columns: 7,
  align: center,
  [minsup], [minconf], [rules], [users without recs], [P\@5], [P\@10], [R\@10],
  [0.08], [0.3], [272,907], [5], [0.241], [0.229], [0.065],
  [0.08], [0.5], [27,773], [5], [0.241], [0.229], [0.065],
  [0.08], [0.7], [1,753], [5], [0.230], [0.199], [0.053],
  [0.10], [0.3], [50,080], [6], [0.241], [0.217], [0.061],
  table.cell(fill: rgb("#e8f0fe"))[*0.10*], table.cell(fill: rgb("#e8f0fe"))[*0.5*], table.cell(fill: rgb("#e8f0fe"))[*9,281*], table.cell(fill: rgb("#e8f0fe"))[*6*], table.cell(fill: rgb("#e8f0fe"))[*0.241*], table.cell(fill: rgb("#e8f0fe"))[*0.218*], table.cell(fill: rgb("#e8f0fe"))[*0.061*],
  [0.10], [0.7], [961], [7], [0.226], [0.179], [0.048],
  [0.12], [0.3], [11,198], [7], [0.239], [0.214], [0.058],
  [0.12], [0.5], [3,230], [7], [0.239], [0.213], [0.058],
  [0.12], [0.7], [548], [8], [0.213], [0.149], [0.038],
  [0.15], [0.3], [2,396], [10], [0.239], [0.198], [0.055],
  [0.15], [0.5], [1,185], [10], [0.241], [0.198], [0.055],
  [0.15], [0.7], [242], [11], [0.193], [0.114], [0.029],
)

- *minconf 0.3 and 0.5 perform the same.* Candidates are ranked by their best rule's confidence, so the top 10 always come from high-confidence rules. The extra low-confidence rules never reach the top. Precision only drops at minconf = 0.7, where useful rules start being removed.
- *Lower minsup helps slightly.* Each step down lets more movies act as antecedents (fewer users without recommendations) and raises P\@10. minsup = 0.08 is about 1 point better than 0.10 at k = 10, but it needs 3× the rules and about 4× the mining time.
- *Conclusion.* minsup = 0.10 with minconf = 0.5 is within about 1 point of the best result while keeping the rule set small, which supports the choice made in Part B.

= Discussion and limitations
- *Coverage.* With minsup = 0.10, only 194 movies can trigger a rule, and only movies liked by at least 49 of 486 training users can be recommended. Users whose taste lies outside this core (user 546, and the 6 users without recommendations) are served poorly. Lowering minsup would widen coverage, but the itemset count grows about 3× per 0.01 (@thresholds).
- *Popularity bias.* Confidence rewards consequents that are liked by most users, so the same few blockbusters (_Forrest Gump_, _Pulp Fiction_, _The Matrix_, _Star Wars_) are recommended to many different users. Even so, the rules are more precise than recommending by popularity alone.
- *Single-antecedent rules.* Each rule looks at one input movie at a time, and the recommender only keeps the best rule per candidate. Rules with larger antecedents, or combining the evidence of several rules, could use more of a user's history.
- *A strict evaluation.* A recommended movie counts as wrong if the user did not rate it, even though they may simply not have watched it yet. The precision values are therefore lower bounds on how useful the recommendations are.
