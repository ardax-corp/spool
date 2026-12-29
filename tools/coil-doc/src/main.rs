//! `coil-doc`: documentation generator; `coil doc` re-execs it.

#[cfg(target_env = "musl")]
#[global_allocator]
static ALLOCATOR: mimalloc::MiMalloc = mimalloc::MiMalloc;

fn main() {
    let args: Vec<String> = std::env::args().collect();
    if args.get(1).map(String::as_str) == Some(coil_doc::completion::SPEC_FLAG) {
        print!("{}", coil_doc::completion::write_spec(&coil_doc::app::command()));
        return;
    }
    std::process::exit(coil_doc::app::run(&args));
}
