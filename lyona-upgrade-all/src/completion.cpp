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
			spec.values = "bash zsh fish elvish powershell";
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

// TEXT in single quotes for elvish or PowerShell, which double a quote.
std::string doubled_quoted(const std::string &text)
{
	std::string out = "'";
	for (char c : text)
		out += c == '\'' ? std::string("''") : std::string(1, c);
	return out + "'";
}

// WORDS (separated by spaces) as quoted list items, separated by SEPARATOR.
std::string quoted_words(const std::string &words, const char *separator)
{
	std::istringstream in(words);
	std::string out;
	for (std::string word; in >> word;)
		out += (out.empty() ? "" : separator) + doubled_quoted(word);
	return out;
}

// Every name of SPEC: -s and --long.
std::vector<std::string> names_of(const Spec &spec)
{
	std::vector<std::string> names;
	for (const auto &s : spec.shorts)
		names.push_back("-" + s);
	for (const auto &l : spec.longs)
		names.push_back("--" + l);
	return names;
}

// Elvish (elv.sh, "Completion API": edit:completion:arg-completer gets the
// words typed so far, the last the one being completed, and outputs
// candidates, which Elvish filters by that word; edit:complete-filename).
// A named fn, since `return` ends a fn and not a lambda.
std::string elvish(const std::vector<Spec> &all)
{
	std::string options;
	std::ostringstream cases;
	for (const auto &spec : all) {
		std::string names;
		for (const auto &name : names_of(spec)) {
			options += (options.empty() ? "" : " ") + doubled_quoted(name);
			names += (names.empty() ? "" : " ") + doubled_quoted(name);
		}
		if (!spec.takes_value)
			continue;
		std::string value;
		if (spec.values == "steps")
			value = "put $@steps";
		else if (spec.values == "file")
			value = "edit:complete-filename $cur";
		else if (!spec.values.empty())
			value = "put " + quoted_words(spec.values, " ");
		cases << "\tif (has-value [" << names << "] $prev) {\n";
		if (spec.value_optional) {
			// -y can stand alone: options after it, its steps otherwise.
			cases << "\t\tif (not (str:has-prefix $cur '-')) {\n";
			if (!value.empty())
				cases << "\t\t\t" << value << "\n";
			cases << "\t\t\treturn\n\t\t}\n";
		} else {
			if (!value.empty())
				cases << "\t\t" << value << "\n";
			cases << "\t\treturn\n";
		}
		cases << "\t}\n";
	}
	std::ostringstream out;
	out << "# elvish completion for lyona-upgrade-all (lyona-upgrade-all --gen-completion elvish)\n"
	    << "use str\n"
	    << "fn complete-lyona-upgrade-all {|@words|\n"
	    << "\tvar steps = [" << quoted_words(step_words(), " ") << "]\n"
	    << "\tvar cur = $words[-1]\n"
	    << "\tvar prev = ''\n"
	    << "\tif (> (count $words) 2) {\n\t\tset prev = $words[-2]\n\t}\n"
	    << cases.str()
	    << "\tput " << options << "\n"
	    << "}\n"
	    << "set edit:completion:arg-completer[lyona-upgrade-all] = $complete-lyona-upgrade-all~\n";
	return out.str();
}

// PowerShell (Register-ArgumentCompleter -Native: the script block gets the
// word being completed and the command's syntax tree, and outputs
// CompletionResult objects; when it outputs none, PowerShell completes file
// names, as --config wants).
std::string powershell(const std::vector<Spec> &all)
{
	std::string options;
	std::ostringstream cases;
	for (const auto &spec : all) {
		std::string names;
		for (const auto &name : names_of(spec)) {
			options += (options.empty() ? "" : ", ") + doubled_quoted(name);
			names += (names.empty() ? "" : ", ") + doubled_quoted(name);
		}
		if (!spec.takes_value)
			continue;
		std::string value;
		if (spec.values == "steps")
			value = "$steps";
		else if (spec.values == "file")
			value = "@()";
		else if (!spec.values.empty())
			value = "@(" + quoted_words(spec.values, ", ") + ")";
		else
			value = "@()";
		cases << "\telseif ($prev -cin @(" << names << ")";
		if (spec.value_optional)
			// -y can stand alone: options after it, its steps otherwise.
			cases << " -and -not $wordToComplete.StartsWith('-')";
		cases << ") { $values = " << value << " }\n";
	}
	std::ostringstream out;
	out << "# PowerShell completion for lyona-upgrade-all (lyona-upgrade-all --gen-completion powershell)\n"
	    << "Register-ArgumentCompleter -Native -CommandName 'lyona-upgrade-all' -ScriptBlock {\n"
	    << "\tparam($wordToComplete, $commandAst, $cursorPosition)\n"
	    << "\t$steps = @(" << quoted_words(step_words(), ", ") << ")\n"
	    << "\t$options = @(" << options << ")\n"
	    << "\t$words = @($commandAst.CommandElements | ForEach-Object { $_.ToString() })\n"
	    << "\t# The word before the one being completed (none typed yet: the last).\n"
	    << "\t$prev = ''\n"
	    << "\tif ($wordToComplete -eq '') { if ($words.Count -ge 2) { $prev = $words[-1] } }\n"
	    << "\telseif ($words.Count -ge 3) { $prev = $words[-2] }\n"
	    << "\t$values = $options\n"
	    << "\tif ($false) { }\n"
	    << cases.str()
	    << "\t$values | Where-Object { $_.StartsWith($wordToComplete) } | ForEach-Object {\n"
	    << "\t\t[System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)\n"
	    << "\t}\n"
	    << "}\n";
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
	if (shell == "elvish")
		return elvish(all);
	if (shell == "powershell")
		return powershell(all);
	return std::nullopt;
}

} // namespace upgrade_all
