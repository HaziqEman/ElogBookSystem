import unittest

import numpy as np

from checker_features import (
    combine_hybrid_features,
    learning_rule,
    make_vectorizer,
    outcome_rule,
    prototype_similarity_features,
)


class CheckerFeatureTests(unittest.TestCase):
    def test_prototype_features_measure_positive_and_negative_similarity(self):
        embeddings = np.array([[1.0, 0.0], [0.0, 1.0]], dtype=np.float32)
        prototypes = {
            "positive": np.array([[1.0, 0.0]], dtype=np.float32),
            "negative": np.array([[0.0, 1.0]], dtype=np.float32),
        }

        actual = prototype_similarity_features(embeddings, prototypes)

        np.testing.assert_allclose(actual, [[1.0, 0.0], [0.0, 1.0]])

    def test_hybrid_matrix_appends_embedding_and_prototype_features(self):
        texts = ["I used Canva for slides", "I used Canva for work"]
        vectorizer = make_vectorizer()
        lexical = vectorizer.fit_transform(texts)
        embeddings = np.array([[1.0, 0.0], [0.8, 0.2]], dtype=np.float32)
        prototypes = {
            "positive": np.array([[1.0, 0.0]], dtype=np.float32),
            "negative": np.array([[0.0, 1.0]], dtype=np.float32),
        }

        actual = combine_hybrid_features(lexical, embeddings, prototypes)

        self.assertEqual(actual.shape, (2, lexical.shape[1] + 2 + 2))

    def test_learning_rule_recognizes_malay_realization_not_routine_work(self):
        self.assertEqual(learning_rule("Saya baru faham cara sistem ini berfungsi."), 1)
        self.assertEqual(learning_rule("I worked on the login page today."), 0)

    def test_outcome_rule_recognizes_results_but_not_activity_verbs(self):
        self.assertEqual(outcome_rule("It work no issues"), 1)
        self.assertEqual(outcome_rule("The page works without any errors."), 1)
        self.assertEqual(outcome_rule("TESTED AND WORKS."), 1)
        self.assertEqual(outcome_rule("Tiada masalah semasa menguji halaman."), 1)
        self.assertEqual(outcome_rule("The result is still in progress."), 1)
        self.assertEqual(outcome_rule("Started working on the payment page."), 0)
        self.assertEqual(outcome_rule("I built slides and created a draft."), 0)


if __name__ == "__main__":
    unittest.main()
