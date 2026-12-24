//! Vigila la regla de capas: `business/` no puede importar `axum` ni `sqlx`.
//! Si alguien lo hace, esta prueba FALLA y el proyecto no pasa `cargo test`.

use std::fs;
use std::path::{Path, PathBuf};

/// Devuelve las líneas de código (sin comentarios) que mencionan alguna librería prohibida.
fn find_violations(source: &str, forbidden: &[&str]) -> Vec<String> {
    source
        .lines()
        .map(str::trim)
        // Los comentarios pueden NOMBRAR axum/sqlx (para explicar la regla); lo prohibido es importarlos.
        .filter(|l| !l.starts_with("//"))
        .filter(|l| forbidden.iter().any(|f| mentions_crate(l, f)))
        .map(String::from)
        .collect()
}

/// `true` si la línea usa la librería como identificador completo (`axum::`, `use sqlx`, `extern crate axum`...).
fn mentions_crate(line: &str, name: &str) -> bool {
    line.match_indices(name).any(|(i, _)| {
        let before_ok = line[..i].chars().last().is_none_or(|c| !(c.is_alphanumeric() || c == '_'));
        let after_ok = line[i + name.len()..].chars().next().is_none_or(|c| !(c.is_alphanumeric() || c == '_'));
        before_ok && after_ok
    })
}

fn rust_files(dir: &Path, out: &mut Vec<PathBuf>) {
    for entry in fs::read_dir(dir).unwrap_or_else(|e| panic!("no se pudo leer {dir:?}: {e}")) {
        let path = entry.unwrap().path();
        if path.is_dir() {
            rust_files(&path, out);
        } else if path.extension().is_some_and(|e| e == "rs") {
            out.push(path);
        }
    }
}

fn check_layer(layer: &str, forbidden: &[&str]) {
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("src").join(layer);
    let mut files = Vec::new();
    rust_files(&dir, &mut files);
    assert!(!files.is_empty(), "no se encontraron archivos en src/{layer}: la prueba no vigila nada");
    let mut problems = Vec::new();
    for f in files {
        for line in find_violations(&fs::read_to_string(&f).unwrap(), forbidden) {
            problems.push(format!("{}: {line}", f.display()));
        }
    }
    assert!(problems.is_empty(), "src/{layer} importa algo prohibido {forbidden:?}:\n{}", problems.join("\n"));
}

#[test]
fn business_does_not_import_axum_or_sqlx() {
    check_layer("business", &["axum", "sqlx"]);
}

#[test]
fn presentation_does_not_import_sqlx() {
    check_layer("presentation", &["sqlx"]);
}

#[test]
fn business_does_not_import_other_layers() {
    check_layer("business", &["presentation", "persistence"]);
}

// ---- Prueba de la prueba: demuestra que el detector SÍ atrapa violaciones ----

#[test]
fn detector_catches_real_imports() {
    let bad = "use axum::Router;\nfn f() { let _ = sqlx::query(\"x\"); }\nuse std::fmt;";
    assert_eq!(find_violations(bad, &["axum", "sqlx"]).len(), 2);
    assert_eq!(find_violations("extern crate axum;", &["axum"]).len(), 1);
    assert_eq!(find_violations("use sqlx;", &["axum", "sqlx"]).len(), 1);
}

#[test]
fn detector_ignores_comments_and_similar_names() {
    let ok = "//! no se debe importar axum ni sqlx\n// use axum::Router;\nlet axum_like = 1;\nlet my_sqlx2 = 2;";
    assert!(find_violations(ok, &["axum", "sqlx"]).is_empty());
}
