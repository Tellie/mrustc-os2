// std-test voor mrustc op OS/2: een gewoon Rust-programma met std.
// Test println!, args/env, bestanden, mappen, tijd, threads, Mutex/Arc,
// HashMap, en (als controle) de struct-groottes uit de libc-crate.
extern crate libc;

use std::collections::HashMap;
use std::fs;
use std::io::{Read, Write};
use std::sync::{Arc, Mutex};
use std::thread;
use std::time::{Duration, Instant};

fn check(name: &str, ok: bool, fails: &mut u32) {
    println!("  [{}] {}", if ok { " ok " } else { "FOUT" }, name);
    if !ok {
        *fails += 1;
    }
}

fn main() {
    let mut fails = 0u32;
    println!("Rust std op OS/2 (mrustc, Rust 1.90)");

    // --- libc-structs moeten even groot zijn als in de kLIBC-headers
    check("libc::stat = 108 bytes", std::mem::size_of::<libc::stat>() == 108, &mut fails);
    check("libc::dirent = 280 bytes", std::mem::size_of::<libc::dirent>() == 280, &mut fails);
    check("libc::sigaction = 16 bytes", std::mem::size_of::<libc::sigaction>() == 16, &mut fails);
    check("libc::passwd = 44 bytes", std::mem::size_of::<libc::passwd>() == 44, &mut fails);
    check("libc::timespec = 8 bytes", std::mem::size_of::<libc::timespec>() == 8, &mut fails);

    // --- args en env
    let args: Vec<String> = std::env::args().collect();
    println!("  args: {:?}", args);
    check("env::args bevat het programma", !args.is_empty(), &mut fails);
    unsafe { std::env::set_var("RUST_OS2_TEST", "ArcaOS") };
    check(
        "env::set_var / var",
        std::env::var("RUST_OS2_TEST").as_deref() == Ok("ArcaOS"),
        &mut fails,
    );
    match std::env::current_dir() {
        Ok(d) => println!("  current_dir: {}", d.display()),
        Err(e) => println!("  current_dir: fout {e}"),
    }

    // --- bestanden en mappen
    let dir = "rust_os2_test.tmp";
    let _ = fs::remove_dir_all(dir);
    check("fs::create_dir", fs::create_dir(dir).is_ok(), &mut fails);
    let path = format!("{dir}/hallo.txt");
    {
        let mut f = fs::File::create(&path).expect("create");
        writeln!(f, "Hallo vanuit Rust op OS/2!").unwrap();
        writeln!(f, "Tweede regel.").unwrap();
    }
    let mut s = String::new();
    fs::File::open(&path).unwrap().read_to_string(&mut s).unwrap();
    check("bestand schrijven + lezen", s.lines().count() == 2, &mut fails);
    let meta = fs::metadata(&path).unwrap();
    check(
        &format!("fs::metadata: {} bytes, is_file", meta.len()),
        meta.len() == s.len() as u64 && meta.is_file(),
        &mut fails,
    );
    let n = fs::read_dir(dir).map(|r| r.count()).unwrap_or(0);
    check("fs::read_dir vindt 1 bestand", n == 1, &mut fails);
    fs::rename(&path, format!("{dir}/nieuw.txt")).unwrap();
    check("fs::rename", fs::metadata(format!("{dir}/nieuw.txt")).is_ok(), &mut fails);
    check("fs::remove_dir_all", fs::remove_dir_all(dir).is_ok(), &mut fails);

    // --- tijd
    let t0 = Instant::now();
    thread::sleep(Duration::from_millis(50));
    let dt = t0.elapsed();
    println!("  sleep(50ms) duurde {:?}", dt);
    // De OS/2-milliseconde-teller loopt in stappen van een timer-tick
    // (vaak ~32 ms), dus ruime marge.
    check("Instant / thread::sleep", dt >= Duration::from_millis(20) && dt < Duration::from_secs(2), &mut fails);
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    check("SystemTime na 2020", now > 1_577_836_800, &mut fails);

    // --- threads, Mutex en Arc
    let counter = Arc::new(Mutex::new(0u32));
    let mut handles = Vec::new();
    for i in 0..4 {
        let c = Arc::clone(&counter);
        handles.push(thread::spawn(move || {
            for _ in 0..1000 {
                *c.lock().unwrap() += 1;
            }
            i * 10
        }));
    }
    let sum: u32 = handles.into_iter().map(|h| h.join().unwrap()).sum();
    // Lock een keer en lees de waarde: twee lock()-aanroepen in een
    // expressie houden onder mrustc de eerste guard nog vast (deadlock).
    let total = *counter.lock().unwrap();
    check(&format!("4 threads x 1000 = {total}"), total == 4000 && sum == 60, &mut fails);

    // --- HashMap (gebruikt de random-seed van het OS)
    let mut m = HashMap::new();
    for w in "de kat zat op de mat en de hond niet".split(' ') {
        *m.entry(w).or_insert(0) += 1;
    }
    check("HashMap", m["de"] == 3, &mut fails);

    if fails == 0 {
        println!("GELUKT - alle std-tests geslaagd");
    } else {
        println!("{fails} test(s) mislukt");
        std::process::exit(1);
    }
}
