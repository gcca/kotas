const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "ticketbooking",
        .root_module = b.createModule(.{
            .root_source_file = b.path("ticketbooking.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    b.installArtifact(exe);

    exe.root_module.addImport("drogon", drogonModule(b, target, optimize));

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();

    const exe_tests = b.addTest(.{
        .root_module = exe.root_module,
    });
    
    const run_exe_tests = b.addRunArtifact(exe_tests);

    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_exe_tests.step);
}

inline fn drogonModule(
    b: *std.Build,
    target: std.Build.ResolvedTarget,
    optimize: std.builtin.Optimize,
) *std.Build.Module {
    const drogon = b.createModule(.{
        .root_source_file = b.path("3rd/drogon.zig"),
        .target = target,
        .optimize = optimize,
    });

    const cpp_std = "-std=c++26";
    const brew_root = "/opt/homebrew/";
    const brew_inc = brew_root ++ "include";
    const brew_lib = brew_root ++ "lib";

    drogon.addCSourceFile(.{
        .file = b.path("3rd/drogon.cpp"),
        .flags = &.{cpp_std},
    });
    drogon.link_libcpp = true;

    drogon.addIncludePath(.{ .cwd_relative = brew_inc });
    drogon.addLibraryPath(.{ .cwd_relative = brew_lib });
    drogon.linkSystemLibrary("drogon", .{});
    drogon.linkSystemLibrary("trantor", .{});
    drogon.linkSystemLibrary("jsoncpp", .{});
    drogon.linkSystemLibrary("z", .{});

    const flags = b.addUpdateSourceFiles();
    flags.addBytesToSource(cpp_std ++ "\n" ++ "-I" ++ brew_inc ++ "\n", "compile_flags.txt");

    const clangd = b.step("clangd", "Clangd compile flags");
    clangd.dependOn(&flags.step);

    return drogon;
}
