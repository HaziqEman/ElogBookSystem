import unittest

from suggestions import (
    extract_tools_and_topics,
    generate_suggestions,
    normalize_text,
    short_draft_reply,
)


class SuggestionTests(unittest.TestCase):
    def test_short_libguide_entry_gets_tool_specific_reply(self):
        result = short_draft_reply("Studied the LibGuide interface.")

        self.assertEqual(result["acknowledged"], "You mentioned LibGuide.")
        self.assertEqual(result["tools_detected"], ["LibGuide"])
        self.assertEqual(
            result["suggestions"],
            ["What did you do with LibGuide, and what was the result?"],
        )

    def test_short_entry_without_known_tool_keeps_generic_prompt(self):
        result = short_draft_reply("Attended meeting.")

        self.assertIsNone(result["acknowledged"])
        self.assertEqual(
            result["suggestions"],
            ["Write 2 to 3 sentences about what you did today."],
        )

    def test_normalize_text_handles_caps_whitespace_and_curly_quotes(self):
        text = "“BUILT THE ADMIN DASHBOARD\nUSING LARAVEL. TESTED AND WORKS.”"

        self.assertEqual(
            normalize_text(text),
            '"built the admin dashboard using laravel. tested and works."',
        )

    def test_vs_studio_code_alias_is_detected_without_topic_fragments(self):
        text = (
            "So today we have meeting and I built the slides, "
            "I use VS Studio code, no issues at all."
        )

        tools, topics = extract_tools_and_topics(text)

        self.assertEqual(tools, ["VS Code"])
        self.assertEqual(topics, ["slides"])

    def test_suggestions_use_detected_tools_topics_and_explicit_outcome(self):
        text = (
            "So today we have meeting and I built the slides, "
            "I use VS Studio code, no issues at all."
        )

        result = generate_suggestions(text, [0.9, 0.2, 0.1, 0.1])

        self.assertEqual(result["tools_detected"], ["VS Code"])
        self.assertEqual(result["topics_detected"], ["slides"])
        self.assertEqual(
            result["suggestions"],
            [
                "What did you learn or figure out while working on slides using VS Code?"
            ],
        )

    def test_known_tools_are_not_asked_for_again(self):
        result = generate_suggestions(
            "I made slides using Canva for the website.", [0.9, 0.1, 0.1, 0.1]
        )

        self.assertIn("Canva", result["tools_detected"])
        self.assertFalse(
            any("Which tool" in suggestion for suggestion in result["suggestions"])
        )

    def test_development_verbs_are_not_extracted_as_topics(self):
        result = generate_suggestions(
            "So today I develop a website for my company. "
            "I'm using Canva to build the slides. It work no issues.",
            [0.9, 0.1, 0.1, 0.1],
        )

        self.assertEqual(result["tools_detected"], ["Canva"])
        self.assertEqual(result["topics_detected"], ["website", "slides"])
        self.assertFalse(
            any("Did you finish" in suggestion for suggestion in result["suggestions"])
        )

    def test_probability_shapes_are_validated(self):
        with self.assertRaises(ValueError):
            generate_suggestions("Draft", [0.5, 0.5])


if __name__ == "__main__":
    unittest.main()
