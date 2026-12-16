class GoPlus < Formula
  desc "Trendvidia \"plus\" fork of Go with extended -buildmode=plugin support"
  homepage "https://github.com/trendvidia/go"
  version "1.27.5a"
  license "BSD-3-Clause"

  # Prebuilt toolchain archives from the release. macOS is arm64-only
  # (no Intel build is published); Linux covers arm64 and x86_64.
  on_macos do
    depends_on arch: :arm64
    on_arm do
      url "https://github.com/trendvidia/go/releases/download/v1.27.5a/go1.27.5-plus.darwin-arm64.tar.gz"
      sha256 "bc21f9b00cfb982b16ee468c24e5b29c4b621491dfc232db0772576cb573104f"
    end
    # Never installed: depends_on above refuses an Intel Mac. `brew tap`
    # loads every formula as each OS/arch, though, and a formula with no
    # url on Intel macOS fails that check and aborts the whole tap.
    on_intel do
      url "https://github.com/trendvidia/go/releases/download/v1.27.5a/go1.27.5-plus.darwin-arm64.tar.gz"
      sha256 "bc21f9b00cfb982b16ee468c24e5b29c4b621491dfc232db0772576cb573104f"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/trendvidia/go/releases/download/v1.27.5a/go1.27.5-plus.linux-arm64.tar.gz"
      sha256 "20f6ef59b8d3d47655c320dd3f6c63d264db1669399c3b0ea21cd1d25ebc79f2"
    end
    on_intel do
      url "https://github.com/trendvidia/go/releases/download/v1.27.5a/go1.27.5-plus.linux-amd64.tar.gz"
      sha256 "71ce3958a7d1fe5de3d1d58d0dfc0d28d62fa8757acea8efe61f4689483a0491"
    end
  end

  def install
    # The archive contains a top-level go/ tree (bin, pkg/tool, src, ...);
    # Homebrew strips it, so install the contents into libexec and expose
    # the tools. GOROOT is derived from the go binary's location.
    libexec.install Dir["*"]

    # Only `goplus` is linked, so this coexists with the stock `go` formula.
    # The real `go` and `gofmt` stay in libexec/bin, unlinked: pipelines put
    # that directory on PATH, the same shape as coreutils' libexec/gnubin.
    bin.install_symlink libexec/"bin/go" => "goplus"

    # Drop testdata carrying non-native binaries (avoids Linux patchelf
    # relocation over foreign objects), matching the upstream formula.
    rm_r(libexec/"src/debug/elf/testdata")
    rm_r(libexec/"src/runtime/pprof/testdata")
    rm_r(libexec/"src/debug/dwarf/testdata")
  end

  def caveats
    <<~EOS
      Only `goplus` is linked, so this installs alongside Homebrew's `go`.
      To make `go` and `gofmt` the fork, for a pipeline or a shell, run:
        export PATH="#{opt_libexec}/bin:$PATH"
    EOS
  end

  test do
    # Must be the fork toolchain, and must be THIS release. The old
    # assertion only checked for "(plus)", which any fork build satisfies,
    # so a stale url/sha pair would still have passed. The toolchain names
    # the release tag (PlusRelease in internal/goversion), so pin to it via
    # version.
    assert_match "(plus v#{version})", shell_output("#{bin}/goplus version")

    # Coexisting with the stock formula depends on this: linking `go` or
    # `gofmt` would collide with it in the prefix's bin.
    assert_equal ["goplus"], bin.children.map { |f| f.basename.to_s }

    # The name pipelines rely on must work too, and find the same GOROOT.
    assert_match "(plus v#{version})", shell_output("#{libexec}/bin/go version")
    assert_equal shell_output("#{libexec}/bin/go env GOROOT"), shell_output("#{bin}/goplus env GOROOT")

    (testpath/"hello.go").write <<~GO
      package main

      import "fmt"

      func main() {
          fmt.Println("Hello World")
      }
    GO

    system bin/"goplus", "fmt", "hello.go"
    assert_equal "Hello World\n", shell_output("#{bin}/goplus run hello.go")

    (testpath/"hello_cgo.go").write <<~GO
      package main

      /*
      #include <stdlib.h>
      #include <stdio.h>
      void hello() { printf("%s\\n", "Hello from cgo!"); fflush(stdout); }
      */
      import "C"

      func main() {
          C.hello()
      }
    GO

    with_env(CGO_ENABLED: "1") do
      assert_equal "Hello from cgo!\n", shell_output("#{bin}/goplus run hello_cgo.go")
    end
  end
end
