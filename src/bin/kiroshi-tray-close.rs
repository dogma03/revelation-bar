use std::{
    collections::BTreeSet,
    env, fs,
    os::unix::fs::MetadataExt,
    process::{Command, Output},
};

unsafe extern "C" {
    fn kill(pid: i32, signal: i32) -> i32;
}

fn busctl(args: &[&str]) -> Result<Output, String> {
    Command::new("busctl")
        .arg("--user")
        .args(args)
        .output()
        .map_err(|error| format!("Не удалось запустить busctl: {error}"))
}

fn busctl_text(args: &[&str]) -> Result<String, String> {
    let result = busctl(args)?;
    if !result.status.success() {
        return Err(String::from_utf8_lossy(&result.stderr).trim().to_owned());
    }
    Ok(String::from_utf8_lossy(&result.stdout).trim().to_owned())
}

fn quoted_strings(input: &str) -> Vec<String> {
    let mut output = Vec::new();
    let mut current = String::new();
    let mut quoted = false;
    let mut escaped = false;

    for ch in input.chars() {
        if !quoted {
            if ch == '"' {
                quoted = true;
                current.clear();
            }
            continue;
        }
        if escaped {
            current.push(match ch {
                'n' => '\n',
                'r' => '\r',
                't' => '\t',
                other => other,
            });
            escaped = false;
        } else if ch == '\\' {
            escaped = true;
        } else if ch == '"' {
            output.push(std::mem::take(&mut current));
            quoted = false;
        } else {
            current.push(ch);
        }
    }
    output
}

fn registered_items() -> Result<Vec<String>, String> {
    let mut last_error = String::new();
    for (service, interface) in [
        (
            "org.kde.StatusNotifierWatcher",
            "org.kde.StatusNotifierWatcher",
        ),
        (
            "org.kde.StatusNotifierWatcher",
            "org.freedesktop.StatusNotifierWatcher",
        ),
        (
            "org.freedesktop.StatusNotifierWatcher",
            "org.freedesktop.StatusNotifierWatcher",
        ),
        (
            "org.freedesktop.StatusNotifierWatcher",
            "org.kde.StatusNotifierWatcher",
        ),
    ] {
        match busctl_text(&[
            "get-property",
            service,
            "/StatusNotifierWatcher",
            interface,
            "RegisteredStatusNotifierItems",
        ]) {
            Ok(value) => return Ok(quoted_strings(&value)),
            Err(error) => last_error = error,
        }
    }
    Err(format!("Не удалось прочитать значки трея: {last_error}"))
}

fn item_identity(item: &str) -> (&str, String) {
    match item.split_once('/') {
        Some((service, path)) => {
            let path = if path.starts_with('/') {
                path.to_owned()
            } else {
                format!("/{path}")
            };
            (service, path)
        }
        None => (item, "/StatusNotifierItem".to_owned()),
    }
}

fn item_id(service: &str, path: &str) -> Option<String> {
    [
        "org.freedesktop.StatusNotifierItem",
        "org.kde.StatusNotifierItem",
    ]
    .iter()
    .find_map(|interface| {
        busctl_text(&["get-property", service, path, interface, "Id"])
            .ok()
            .and_then(|value| quoted_strings(&value).into_iter().next())
    })
}

fn process_id(service: &str) -> Option<u32> {
    let value = busctl_text(&[
        "call",
        "org.freedesktop.DBus",
        "/org/freedesktop/DBus",
        "org.freedesktop.DBus",
        "GetConnectionUnixProcessID",
        "s",
        service,
    ])
    .ok()?;
    value.split_whitespace().nth(1)?.parse().ok()
}

fn close_item(target_id: &str) -> Result<(), String> {
    let mut matches = BTreeSet::new();
    for item in registered_items()? {
        let (service, path) = item_identity(&item);
        if item_id(service, &path).as_deref() == Some(target_id) {
            if let Some(pid) = process_id(service) {
                matches.insert(pid);
            }
        }
    }

    if matches.is_empty() {
        return Err(format!("Процесс для значка «{target_id}» не найден"));
    }
    if matches.len() > 1 {
        return Err(format!(
            "Для значка «{target_id}» найдено несколько процессов; ничего не закрыто"
        ));
    }

    let pid = *matches.iter().next().unwrap();
    let self_uid = fs::metadata("/proc/self")
        .map_err(|error| format!("Не удалось определить владельца процесса: {error}"))?
        .uid();
    let target_uid = fs::metadata(format!("/proc/{pid}"))
        .map_err(|error| format!("Процесс уже завершился: {error}"))?
        .uid();
    if target_uid != self_uid {
        return Err("Нельзя завершить процесс другого пользователя".to_owned());
    }
    if process_id_for_matches(target_id)? != pid {
        return Err("Владелец значка изменился; процесс не закрыт".to_owned());
    }

    let pid = i32::try_from(pid).map_err(|_| "Некорректный PID процесса".to_owned())?;
    let result = unsafe { kill(pid, 15) };
    if result != 0 {
        return Err(format!("Не удалось отправить сигнал завершения: {}", std::io::Error::last_os_error()));
    }
    Ok(())
}

fn process_id_for_matches(target_id: &str) -> Result<u32, String> {
    let mut matches = BTreeSet::new();
    for item in registered_items()? {
        let (service, path) = item_identity(&item);
        if item_id(service, &path).as_deref() == Some(target_id) {
            if let Some(pid) = process_id(service) {
                matches.insert(pid);
            }
        }
    }
    if matches.len() != 1 {
        return Err("Владелец значка изменился; процесс не закрыт".to_owned());
    }
    Ok(*matches.iter().next().unwrap())
}

fn main() {
    let Some(id) = env::args().nth(1) else {
        eprintln!("Использование: kiroshi-tray-close <tray-item-id>");
        std::process::exit(2);
    };
    if let Err(error) = close_item(&id) {
        eprintln!("{error}");
        std::process::exit(1);
    }
}
