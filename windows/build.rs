fn main() {
    // Fluent widgets (Windows 11 look); light/dark is set per window from the app's Theme setting.
    let config = slint_build::CompilerConfiguration::new().with_style("fluent".into());
    slint_build::compile_with_config("ui/app.slint", config).expect("Slint UI failed to compile");

    // The .exe's icon, version info and manifest (per-monitor DPI aware, common controls v6).
    #[cfg(windows)]
    {
        println!("cargo:rerun-if-changed=assets/app.rc");
        println!("cargo:rerun-if-changed=assets/app.manifest");
        println!("cargo:rerun-if-changed=assets/SecondBrain.ico");
        embed_resource::compile("assets/app.rc", embed_resource::NONE)
            .manifest_optional()
            .expect("embedding the Windows resources failed");
    }
}
