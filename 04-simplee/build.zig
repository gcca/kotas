const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "simplee",
        .root_module = appModule(b, target, optimize),
    });
    addNativeDependencies(b, exe.root_module);
    b.installArtifact(exe);

    const check = b.addExecutable(.{
        .name = "simplee",
        .root_module = appModule(b, target, optimize),
    });
    b.step("check", "Check Zig code without compiling native dependencies").dependOn(&check.step);

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();

    const exe_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("3rd/oreo.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });

    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_exe_tests.step);

    const fmt = b.addFmt(.{ .paths = &.{b.path(".")} });
    b.step("fmt", "Format files").dependOn(&fmt.step);

    const clangfmt = b.addSystemCommand(&.{ "clang-format", "-i", "3rd/oreo.cpp" });
    fmt.step.dependOn(&clangfmt.step);

    const fmtcheck = b.addFmt(.{ .paths = &.{b.path(".")}, .check = true });
    b.step("fmtcheck", "Check formatting").dependOn(&fmtcheck.step);

    const clangfmtcheck = b.addSystemCommand(&.{ "clang-format", "--dry-run", "--Werror", "3rd/oreo.cpp" });
    fmtcheck.step.dependOn(&clangfmtcheck.step);
}

fn appModule(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
) *std.Build.Module {
    const app = b.createModule(.{
        .root_source_file = b.path("simplee.zig"),
        .target = target,
        .optimize = optimize,
    });
    app.addImport("oreo", b.createModule(.{
        .root_source_file = b.path("3rd/oreo.zig"),
        .target = target,
        .optimize = optimize,
    }));
    return app;
}

fn addNativeDependencies(b: *std.Build, app: *std.Build.Module) void {
    const cpp_std = "-std=c++26";
    const brew_root = "/opt/homebrew/";
    const brew_inc = brew_root ++ "include";
    const brew_lib = brew_root ++ "lib";

    app.addCSourceFile(.{
        .file = b.path("3rd/oreo.cpp"),
        .flags = &.{cpp_std},
    });
    app.link_libcpp = true;

    const llhttp = b.path("3rd/llhttp");
    app.addIncludePath(llhttp);
    app.addCSourceFiles(.{
        .root = llhttp,
        .files = &.{ "llhttp.c", "native/api.c", "native/http.c" },
        .flags = &.{"-std=c11"},
    });

    app.addIncludePath(.{ .cwd_relative = brew_inc });
    app.addLibraryPath(.{ .cwd_relative = brew_lib });
    app.linkSystemLibrary("trantor", .{ .use_pkg_config = .no });
    app.linkSystemLibrary("z", .{ .use_pkg_config = .no });

    const flags = b.addUpdateSourceFiles();
    flags.addBytesToSource(cpp_std ++ "\n" ++ "-I3rd/llhttp\n" ++ "-I" ++ brew_inc ++ "\n", "compile_flags.txt");

    const clangd = b.step("clangd", "Clangd compile flags");
    clangd.dependOn(&flags.step);
}
