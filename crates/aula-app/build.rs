#[path = "src/icon.rs"]
mod icon;

fn main() {
    println!("cargo:rerun-if-changed=src/icon.rs");
    println!("cargo:rerun-if-changed=build.rs");
    println!("cargo:rerun-if-env-changed=KEYLUX_ICON_OUTPUT");
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() != Ok("windows") {
        return;
    }

    let path = std::path::PathBuf::from(std::env::var_os("OUT_DIR").unwrap()).join("Keylux-VN.ico");
    let frames: Vec<image::codecs::ico::IcoFrame<'_>> = [16u32, 32, 48, 64, 128]
        .into_iter()
        .map(|size| {
            let (rgba, width, height) = icon::icon_rgba_sized(size);
            image::codecs::ico::IcoFrame::as_png(
                &rgba,
                width,
                height,
                image::ExtendedColorType::Rgba8,
            )
            .expect("encode ICO frame")
        })
        .collect();
    let mut ico_file = std::fs::File::create(&path).expect("create Windows icon");
    image::codecs::ico::IcoEncoder::new(&mut ico_file)
        .encode_images(&frames)
        .expect("write Windows multi-size icon");
    drop(ico_file);

    if let Some(output) = std::env::var_os("KEYLUX_ICON_OUTPUT") {
        let output = std::path::PathBuf::from(output);
        if let Some(parent) = output.parent() {
            std::fs::create_dir_all(parent).expect("create installer icon directory");
        }
        std::fs::copy(&path, output).expect("export installer icon");
    }

    let version = env!("CARGO_PKG_VERSION");
    let mut res = winresource::WindowsResource::new();
    res.set_icon(path.to_str().expect("UTF-8 icon path"));
    res.set("ProductName", "Keylux VN");
    res.set("FileDescription", "Keylux VN - Keyboard RGB Control");
    res.set("CompanyName", "Do Minh Quang");
    res.set(
        "LegalCopyright",
        "Developed and maintained by Do Minh Quang (based on Keylux, MIT/Apache-2.0)",
    );
    res.set("OriginalFilename", "KeyluxVN.exe");
    res.set("InternalName", "KeyluxVN");
    res.set("ProductVersion", version);
    res.set("FileVersion", version);
    res.compile().expect("embed Windows executable icon");
}
