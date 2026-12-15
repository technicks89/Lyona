// lyona-upgrade-all: shell completion scripts (#594). Clean-room: see
// completion.hpp.
#include "completion.hpp"

#include "catalog.hpp"

#include <sstream>
#include <vector>

namespace upgrade_all {

namespace {

// One option as the scripts need it.
struct Spec {
	std::vector<std::string> shorts; // without "-"
	std::vector<std::string> longs;  // without "--"
	std::string description;
	bool takes_value = false;
	bool value_optional = false; // -y: alone, or with steps
	// What its value is: "steps", "file", or the words it can be.
	std::string values;
};

// The written steps, which --only, --disable and -y take.
std::string step_words()
{
	std::string words;
	for (const auto &entry : catalog())
		if (entry.coverage == Coverage::Implemented)
			words += (words.empty() ? "" : " ") + entry.name;
	return words;
}

std::vector<Spec> specs(const CLI::App &app)
{
	std::vector<Spec> out;
	for (const CLI::Option *option : app.get_options()) {
		Spec spec;
		spec.shorts = option->get_snames();
		spec.longs = option->get_lnames();
		if (spec.shorts.empty() && spec.longs.empty())
			continue;
		spec.description = option->get_description();
		// A flag expects no value (CLI11: expected_max 0).
		spec.takes_value = option->get_expected_max() > 0;
		spec.value_optional = spec.takes_value && option->get_expected_min() == 0;
		const std::string &name = spec.longs.empty() ? spec.shorts.front() : spec.longs.front();
		if (name == "only" || name == "disable" || name == "yes")
			spec.values = "steps";
		else if (name == "config")
			spec.values = "file";
		else if (name == "run-type")
			spec.values = "dry wet damp";
		else if (name == "notify-end")
			spec.values = "always never on_failure";
		else if (name == "gen-completion")
			spec.values = "bash zsh fish";
		out.push_back(spec);
	}
	return out;
}

// TEXT in single quotes for a POSIX shell, fish or zsh.
std::string single_quoted(const std::string &text)
{
	std::string out = "'";
	for (char c : text)
		out += c == '\'' ? std::string("'\\''") : std::string(1, c);
	return out + "'";
}

std::string bash(const std::vector<Spec> &all)
{
	std::string words;
	std::ostringstream cases;
	for (const auto &spec : all) {
		std::string names;
		for (const auto &s : spec.shorts)
			names += (names.empty() ? "-" : "|-") + s;
		for (const auto &l : spec.longs)
			names += (names.empty() ? "--" : "|--") + l;
		for (const auto &s : spec.shorts)
			words += (words.empty() ? "-" : " -") + s;
		for (const auto &l : spec.longs)
			words += (words.empty() ? "--" : " --") + l;
		if (!spec.takes_value)
			continue;
		cases << "\t" << names << ")\n";
		std::string value;
		if (spec.values == "steps")
			value = "mapfile -t COMPREPLY < <(compgen -W \"$steps\" -- \"$cur\")";
		else if (spec.values == "file")
			value = "mapfile -t COMPREPLY < <(compgen -f -- \"$cur\")";
		else if (!spec.values.empty())
			value = "mapfile -t COMPREPLY < <(compgen -W " + single_quoted(spec.values) + " -- \"$cur\")";
		if (spec.value_optional) {
			// -y can stand alone: options after it, its steps otherwise.
			cases << "\t\tif [[ $cur != -* ]]; then\n";
			if (!value.empty())
				cases << "\t\t\t" << value << "\n";
			cases << "\t\t\treturn\n\t\tfi\n\t\t;;\n";
			continue;
		}
		if (!value.empty())
			cases << "\t\t" << value << "\n";
		cases << "\t\treturn\n\t\t;;\n";
	}
	std::ostringstream out;
	out << "# bash completion for lyona-upgrade-all (lyona-upgrade-all --gen-completion bash)\n"
	    << "_lyona_upgrade_all()\n{\n"
	    << "\tlocal cur=${COMP_WORDS[COMP_CWORD]} prev=${COMP_WORDS[COMP_CWORD - 1]}\n"
	    << "\tlocal steps=" << single_quoted(step_words()) << "\n"
	    << "\tCOMPREPLY=()\n"
	    << "\tcase $prev in\n"
	    << cases.str()
	    << "\tesac\n"
	    << "\tmapfile -t COMPREPLY < <(compgen -W " << single_quoted(words) << " -- \"$cur\")\n"
	    << "}\n"
	    << "complete -F _lyona_upgrade_all lyona-upgrade-all\n";
	return out.str();
}

// A zsh _arguments description: no brackets or colons, which end it.
std::string zsh_text(const std::string &text)
{
	std::string out;
	for (char c : text) {
		if (c == '[' || c == '(')
			out += '(';
		else if (c == ']' || c == ')')
			out += ')';
		else if (c == ':')
			out += ' ';
		else
			out += c;
	}
	return out;
}

std::string zsh(const std::vector<Spec> &all)
{
	std::ostringstream out;
	out << "#compdef lyona-upgrade-all\n"
	    << "# zsh completion for lyona-upgrade-all (lyona-upgrade-all --gen-completion zsh)\n"
	    << "local -a steps\n"
	    << "steps=(" << step_words() << ")\n"
	    << "_arguments -s \\\n";
	for (const auto &spec : all) {
		std::vector<std::string> names;
		for (const auto &s : spec.shorts)
			names.push_back("-" + s);
		for (const auto &l : spec.longs)
			names.push_back("--" + l);
		std::string action;
		if (spec.takes_value) {
			if (spec.values == "steps")
				action = spec.value_optional ? "::step:($steps)" : ":step:($steps)";
			else if (spec.values == "file")
				action = ":file:_files";
			else if (!spec.values.empty())
				action = ":value:(" + spec.values + ")";
			else
				action = ":value: ";
		}
		// Step lists and the like can be given more than once, and -v twice.
		bool verbose = !spec.longs.empty() && spec.longs.front() == "verbose";
		std::string repeat = spec.takes_value || verbose ? "*" : "";
		for (const auto &name : names) {
			std::string text = repeat + name + "[" + zsh_text(spec.description) + "]" + action;
			// $steps must reach _arguments unquoted, the rest quoted.
			std::string word = single_quoted(text);
			std::string::size_type at = word.find("$steps");
			if (at != std::string::npos)
				word = word.substr(0, at) + "'\"$steps\"'" + word.substr(at + 6);
			out << "\t" << word << " \\\n";
		}
	}
	out << "\t&& return 0\n";
	return out.str();
}

std::string fish(const std::vector<Spec> &all)
{
	std::ostringstream out;
	out << "# fish completion for lyona-upgrade-all (lyona-upgrade-all --gen-completion fish)\n"
	    << "complete -c lyona-upgrade-all -f\n";
	for (const auto &spec : all) {
		out << "complete -c lyona-upgrade-all";
		for (const auto &s : spec.shorts)
			out << " -s " << s;
		for (const auto &l : spec.longs)
			out << " -l " << l;
		if (!spec.description.empty())
			out << " -d " << single_quoted(spec.description);
		if (spec.takes_value) {
			if (spec.values == "steps")
				// -y alone still works: fish only offers the steps after it.
				out << " -x -a " << single_quoted(step_words());
			else if (spec.values == "file")
				out << " -r -F";
			else if (!spec.values.empty())
				out << " -x -a " << single_quoted(spec.values);
			else
				out << " -x";
		}
		out << '\n';
	}
	return out.str();
}

} // namespace

std::optional<std::string> completion_script(const std::string &shell, const CLI::App &app)
{
	auto all = specs(app);
	if (shell == "bash")
		return bash(all);
	if (shell == "zsh")
		return zsh(all);
	if (shell == "fish")
		return fish(all);
	return std::nullopt;
}

} // namespace upgrade_all
