class E2E
  function "A release builds two gems from a core schema: dagger-sdk, the library alone, and dagger-clients-core, " \
           "the scope's core, which requires dagger-sdk at exactly its version; both install and load alone.",
           check: true
  #: (ws: Core::Workspace) -> void
  def libraries_dist_check(ws:)
    dist = sdk.libraries.dist(version: "1.0.0-beta.99", schema: ws.file(path: "/test/fixtures/core-schema.json"))
    gems = %w[dagger-clients-core-1.0.0.beta.99.gem dagger-sdk-1.0.0.beta.99.gem]
    check(dist.entries.sort == gems, "dist holds #{dist.entries.sort}, not #{gems}")
    image = ws.file(path: "/images/ruby/Dockerfile").contents[/^FROM (\S+)/, 1]
    unpacked = core.container.from(address: image)
                   .with_directory(path: "/dist", source: dist).with_workdir(path: "/dist")
                   .with_exec(args: ["sh", "-c", "for gem in *.gem; do gem unpack \"$gem\"; done"])
    script = "ARGV.each { s = Gem::Package.new(it).spec; puts [s.full_name, *s.dependencies].join(' ') }"
    specs = unpacked.with_exec(args: ["ruby", "-rrubygems/package", "-e", script, *gems]).stdout
    want = "dagger-clients-core-1.0.0.beta.99 dagger-sdk (= 1.0.0.beta.99)\ndagger-sdk-1.0.0.beta.99\n"
    check(specs == want, "the gems are #{specs.inspect}, not #{want.inspect}")
    library = unpacked.directory(path: "dagger-sdk-1.0.0.beta.99")
    check(library.entries.sort == %w[LICENSE exe/ lib/ sig/], "dagger-sdk holds #{library.entries.sort}")
    check(same_files?(library.directory(path: "lib"), ws.directory(path: "/sdk/lib")), "dagger-sdk is not the library")
    client = unpacked.directory(path: "dagger-clients-core-1.0.0.beta.99")
    check(client.entries.sort == %w[lib/ sig/], "dagger-clients-core holds #{client.entries.sort}")
    digest = client.file(path: "lib/dagger/clients/core.rb").contents[/CORE_DIGEST = "([^"]+)"/, 1]
    check(digest == core_digest(ws.directory(path: "/")), "dagger-clients-core is not the scope's core: #{digest}")
    sdk.libraries.check(dist:)
  end
end
