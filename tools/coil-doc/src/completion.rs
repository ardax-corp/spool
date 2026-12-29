//! `coil-doc --completion-spec`: its command line in the format `coil
//! completions` and `spool completions` read. The format is documented in
//! coil-lang's `coil-args/src/completion.rs`.

use clap::{Arg, ArgAction, Command, ValueHint};

/// Asks for the spec instead of running.
pub const SPEC_FLAG: &str = "--completion-spec";

fn field(s: &str) -> String {
    s.replace(['\t', '\n', '\r'], " ")
}

fn first_line(s: Option<String>) -> String {
    s.and_then(|s| s.lines().next().map(str::to_string)).unwrap_or_default()
}

fn hint_of(arg: &Arg) -> String {
    if arg.is_hide_possible_values_set() {
        return String::new();
    }
    let values: Vec<String> = arg
        .get_possible_values()
        .iter()
        .filter(|v| !v.is_hide_set())
        .map(|v| v.get_name().to_string())
        .collect();
    if !values.is_empty() {
        return format!("values:{}", values.join(","));
    }
    match arg.get_value_hint() {
        ValueHint::FilePath | ValueHint::AnyPath => "file".to_string(),
        ValueHint::DirPath => "dir".to_string(),
        ValueHint::ExecutablePath | ValueHint::CommandName => "exe".to_string(),
        _ => String::new(),
    }
}

fn takes_value(arg: &Arg) -> bool {
    arg.get_action().takes_values() && arg.get_num_args().is_none_or(|n| n.takes_values())
}

fn many(arg: &Arg) -> bool {
    matches!(arg.get_action(), ArgAction::Append) || arg.get_num_args().is_some_and(|n| n.max_values() > 1)
}

/// `cmd` (and its visible subcommands) as a spec.
pub fn write_spec(cmd: &Command) -> String {
    let mut out = String::new();
    write_command(cmd, &[], &mut out);
    out
}

fn write_command(cmd: &Command, path: &[&str], out: &mut String) {
    let p = path.join(" ");
    let about = first_line(cmd.get_about().map(|s| s.to_string()));
    if path.is_empty() {
        out.push_str(&format!("cmd\t{}\t{}\n", field(cmd.get_name()), field(&about)));
    } else {
        out.push_str(&format!("cmd\t{p}\t{}\n", field(&about)));
    }
    for alias in cmd.get_visible_aliases() {
        out.push_str(&format!("alias\t{p}\t{}\n", field(alias)));
    }
    for arg in cmd.get_arguments() {
        if arg.is_hide_set() {
            continue;
        }
        let help = field(&first_line(arg.get_help().map(|s| s.to_string())));
        if arg.is_positional() {
            let name = arg
                .get_value_names()
                .and_then(|v| v.first().map(|s| s.to_string()))
                .unwrap_or_else(|| arg.get_id().to_string());
            let many = if many(arg) { "1" } else { "0" };
            out.push_str(&format!("arg\t{p}\t{}\t{}\t{many}\t{help}\n", field(&name), hint_of(arg)));
            continue;
        }
        let long = arg.get_long().unwrap_or("");
        let short = arg.get_short().map(|c| c.to_string()).unwrap_or_default();
        if long.is_empty() && short.is_empty() {
            continue;
        }
        let (value, hint) = if takes_value(arg) {
            let name = arg
                .get_value_names()
                .and_then(|v| v.first().map(|s| s.to_string()))
                .unwrap_or_else(|| arg.get_id().to_string().to_uppercase());
            (name, hint_of(arg))
        } else {
            (String::new(), String::new())
        };
        out.push_str(&format!("flag\t{p}\t{long}\t{short}\t{}\t{hint}\t{help}\n", field(&value)));
    }
    for sub in cmd.get_subcommands() {
        if sub.is_hide_set() {
            continue;
        }
        let mut deeper = path.to_vec();
        deeper.push(sub.get_name());
        write_command(sub, &deeper, out);
    }
}
