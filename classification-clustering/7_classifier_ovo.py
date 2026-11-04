"""
One-vs-one multiclass SVM built from binary SVMs (Section 1, Task 1a and 1c).

python 7_classifier_ovo.py <path to test file>   writes the predictions to ovo.csv
python 7_classifier_ovo.py --tune                runs the stratified 5-fold grid search
"""
import os
import sys
import itertools

import numpy as np
import pandas as pd
from sklearn.svm import SVC
from sklearn.model_selection import StratifiedKFold
from sklearn.metrics import accuracy_score, f1_score

# training data is read from the folder this script is in (or the current folder if it is not there)
HERE = os.path.dirname(os.path.abspath(__file__))
TRAIN_FILE = "Customer_train.csv"
# cv tables are saved here; the predictions still go to the folder the script is run from, as the spec asks
RESULTS_DIR = os.path.join(HERE, "results")
TARGET = "Segmentation"

# fixed seed so the cv folds are reproducible
RANDOM_STATE = 42

# best configuration from --tune (picked on mean macro-F1)
BEST_PARAMS = dict(kernel="rbf", C=10.0, gamma=0.1, class_weight="balanced")


def find_train_path():
    """Path to Customer_train.csv, looked for next to this script first and then in the current folder."""
    for folder in (HERE, os.getcwd()):
        path = os.path.join(folder, TRAIN_FILE)
        if os.path.isfile(path):
            return path
    sys.exit(f"Could not find {TRAIN_FILE}. Put it in the same folder as this script ({HERE}).")


class Preprocessor:
    """Imputes, encodes and scales the customer attributes, with every statistic learned in fit()."""

    NUMERIC = ["Age", "Work_Experience", "Family_Size"]
    ORDINAL = {"Spending_Score": {"Low": 0, "Average": 1, "High": 2}}
    BINARY = {"Gender": "Male", "Ever_Married": "Yes", "Graduated": "Yes"}   # value that is encoded as 1
    NOMINAL = ["Profession", "Var_1"]
    # ID is only an identifier, so it is not used as a feature

    def fit(self, df):
        self.num_median = {c: df[c].median() for c in self.NUMERIC}
        self.ord_fill = {c: df[c].map(m).median() for c, m in self.ORDINAL.items()}
        self.bin_mode = {c: df[c].mode()[0] for c in self.BINARY}
        # missing nominal values get their own "Unknown" level; a level never seen in training becomes an all-zero row
        self.levels = {c: sorted(df[c].fillna("Unknown").unique()) for c in self.NOMINAL}

        dense = self._dense(df)
        self.mean = dense.mean(axis=0)
        self.std = dense.std(axis=0)
        self.std[self.std == 0] = 1.0
        return self

    def _dense(self, df):
        """Numeric and ordinal columns after imputation, before scaling."""
        cols = [df[c].fillna(self.num_median[c]).to_numpy(float) for c in self.NUMERIC]
        # keeping the Low < Average < High order as 0 < 1 < 2 instead of one-hot encoding it
        cols += [df[c].map(m).fillna(self.ord_fill[c]).to_numpy(float) for c, m in self.ORDINAL.items()]
        return np.column_stack(cols)

    def transform(self, df):
        # standardising only the numeric/ordinal columns; the 0/1 columns are already on a comparable scale
        dense = (self._dense(df) - self.mean) / self.std
        binary = np.column_stack([(df[c].fillna(self.bin_mode[c]) == pos).to_numpy(float)
                                  for c, pos in self.BINARY.items()])
        onehot = [np.column_stack([(df[c].fillna("Unknown") == lv).to_numpy(float) for lv in self.levels[c]])
                  for c in self.NOMINAL]
        return np.hstack([dense, binary] + onehot)

    def fit_transform(self, df):
        return self.fit(df).transform(df)


class OvOSVM:
    """K(K-1)/2 binary SVMs, one per pair of classes, combined by majority voting."""

    def __init__(self, kernel="rbf", C=1.0, gamma="scale", class_weight=None, degree=3, coef0=0.0):
        # degree and coef0 are only used by the poly kernel
        self.params = dict(kernel=kernel, C=C, gamma=gamma, class_weight=class_weight, degree=degree, coef0=coef0)

    def fit(self, X, y):
        y = np.asarray(y)
        self.classes_ = np.unique(y)
        self.prior_ = {c: np.mean(y == c) for c in self.classes_}
        self.models_ = {}
        for a, b in itertools.combinations(self.classes_, 2):
            # training each pair only on the rows of those two classes, with a as 1 and b as 0
            mask = (y == a) | (y == b)
            yb = (y[mask] == a).astype(int)
            self.models_[(a, b)] = SVC(**self.params, cache_size=1000).fit(X[mask], yb)
        return self

    def predict(self, X):
        K, n = len(self.classes_), X.shape[0]
        idx = {c: i for i, c in enumerate(self.classes_)}
        votes = np.zeros((n, K))
        conf = np.zeros((n, K))      # summed signed margins in favour of each class
        for (a, b), m in self.models_.items():
            f = m.decision_function(X)        # positive means a wins
            votes[:, idx[a]] += f > 0
            votes[:, idx[b]] += f <= 0
            conf[:, idx[a]] += f
            conf[:, idx[b]] -= f

        # ties in the vote are broken by the larger summed margin, then by the larger training prior,
        # so the result never depends on the order of the class labels
        prior = np.array([self.prior_[c] for c in self.classes_])
        pred = []
        for i in range(n):
            cand = np.flatnonzero(votes[i] == votes[i].max())
            if len(cand) > 1:
                cand = cand[np.isclose(conf[i, cand], conf[i, cand].max())]
            if len(cand) > 1:
                cand = cand[prior[cand] == prior[cand].max()]
            pred.append(self.classes_[cand[0]])
        self.n_ties_ = int(np.sum(np.sum(votes == votes.max(axis=1, keepdims=True), axis=1) > 1))
        return np.array(pred)


def param_grid():
    """Kernel, C, gamma, degree and class weight combinations searched in --tune."""
    grid = []
    for C in [0.1, 1, 10]:
        for cw in [None, "balanced"]:
            grid.append(dict(kernel="linear", C=C, gamma="scale", class_weight=cw))
            for g in [0.001, 0.01, 0.1, 1]:
                grid.append(dict(kernel="rbf", C=C, gamma=g, class_weight=cw))
            # coef0=1 keeps the lower-order terms in the poly kernel; gamma=1 is left out as it makes training very slow
            for d in [2, 3]:
                for g in [0.01, 0.1]:
                    grid.append(dict(kernel="poly", C=C, gamma=g, degree=d, coef0=1.0, class_weight=cw))
    return grid


def cross_validate(model_cls, df, params, k=5, seed=RANDOM_STATE):
    """Mean and std of accuracy and macro-F1 over stratified k-fold cv."""
    y = df[TARGET].to_numpy()
    skf = StratifiedKFold(n_splits=k, shuffle=True, random_state=seed)
    acc, mf1 = [], []
    for tr, va in skf.split(df, y):
        # fitting the preprocessing inside the fold so nothing leaks from the validation rows
        prep = Preprocessor().fit(df.iloc[tr])
        Xtr, Xva = prep.transform(df.iloc[tr]), prep.transform(df.iloc[va])
        pred = model_cls(**params).fit(Xtr, y[tr]).predict(Xva)
        acc.append(accuracy_score(y[va], pred))
        mf1.append(f1_score(y[va], pred, average="macro"))
    return np.mean(acc), np.std(acc), np.mean(mf1), np.std(mf1)


def tune(model_cls, k=5):
    """Runs every configuration of the grid on the same folds and returns the results sorted by macro-F1."""
    from joblib import Parallel, delayed
    df = pd.read_csv(find_train_path())
    grid = param_grid()
    res = Parallel(n_jobs=-1)(delayed(cross_validate)(model_cls, df, p, k) for p in grid)
    rows = [{**p, "acc_mean": r[0], "acc_std": r[1], "macroF1_mean": r[2], "macroF1_std": r[3]}
            for p, r in zip(grid, res)]
    table = pd.DataFrame(rows).sort_values("macroF1_mean", ascending=False)
    table["gamma"] = np.where(table.kernel == "linear", "-", table.gamma.astype(str))
    table["class_weight"] = table.class_weight.fillna("none")
    table["degree"] = [str(int(d)) if k == "poly" else "-" for k, d in zip(table.kernel, table.degree)]
    table["coef0"] = [str(c) if k == "poly" else "-" for k, c in zip(table.kernel, table.coef0)]
    cols = ["kernel", "C", "gamma", "degree", "coef0", "class_weight",
            "acc_mean", "acc_std", "macroF1_mean", "macroF1_std"]
    return table[cols].reset_index(drop=True)


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: python 7_classifier_ovo.py <path to test file> | --tune")

    if sys.argv[1] == "--tune":
        table = tune(OvOSVM)
        pd.set_option("display.width", 200)
        print(table.round(4).to_string())
        os.makedirs(RESULTS_DIR, exist_ok=True)
        table.to_csv(os.path.join(RESULTS_DIR, "ovo_cv_results.csv"), index=False)
        return

    # training on the full training set takes about a second, so no saved model is needed
    train = pd.read_csv(find_train_path())
    test = pd.read_csv(sys.argv[1])
    prep = Preprocessor().fit(train)
    model = OvOSVM(**BEST_PARAMS).fit(prep.transform(train), train[TARGET].to_numpy())
    pred = model.predict(prep.transform(test))

    pd.DataFrame({"predicted": pred}).to_csv("ovo.csv", index=False)
    print(f"Wrote ovo.csv: {len(pred)} rows | {model.n_ties_} vote ties broken")


if __name__ == "__main__":
    main()
