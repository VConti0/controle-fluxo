// Confere tipos de arquivos Luau contra definições de tipos do Roblox.
// Uso: typecheck <definicoes.d.luau> <manifesto.tsv>
// O manifesto tem uma linha por módulo: caminho virtual (game/...) <TAB> arquivo.
use luau_analyze::{CheckOptions, Checker, Severity};
use std::{env, fs, process};

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    if args.len() != 2 {
        eprintln!("uso: typecheck <definicoes.d.luau> <manifesto.tsv>");
        process::exit(2);
    }
    env::set_var("LUAU_MANIFEST", &args[1]);
    let mut checker = Checker::new().expect("checker");
    let defs = fs::read_to_string(&args[0]).expect("definicoes");
    if let Err(e) = checker.add_definitions(&defs) {
        eprintln!("definicoes invalidas: {e}");
        process::exit(2);
    }
    let manifest = fs::read_to_string(&args[1]).expect("manifesto");
    let mut errors = 0usize;
    let mut files = 0usize;
    for line in manifest.lines() {
        let Some((module, path)) = line.split_once('\t') else { continue };
        files += 1;
        let source = fs::read_to_string(path).expect("arquivo");
        let options = CheckOptions { module_name: Some(module), ..Default::default() };
        match checker.check_with_options(&source, options) {
            Ok(result) => {
                for d in &result.diagnostics {
                    let sev = match d.severity {
                        Severity::Error => "erro",
                        _ => "aviso",
                    };
                    if matches!(d.severity, Severity::Error) {
                        errors += 1;
                    }
                    println!("{path}:{}:{}: {sev}: {}", d.line + 1, d.col + 1, d.message);
                }
                if result.timed_out {
                    println!("{path}: tempo esgotado");
                }
            }
            Err(e) => {
                errors += 1;
                println!("{path}: falha ao conferir: {e}");
            }
        }
    }
    eprintln!("{errors} erro(s) em {files} arquivo(s)");
    process::exit(if errors > 0 { 1 } else { 0 });
}
