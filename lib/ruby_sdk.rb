require "dagger"
require "dagger/clients/core"
require_relative "ruby_sdk/scope"
require_relative "ruby_sdk/steep"

# The Ruby half of the SDK module. ruby-sdk.dang declares the functions and
# their types, and runs these through lib/ruby_sdk/call.rb.
class RubySdk
  TEMPLATES = %w[default empty].freeze

  attr_reader :template, :ruby_version, :generate_libraries

  def initialize(template:, ruby_version:, target_version:, generate_libraries:)
    @template = template
    @ruby_version = ruby_version
    @target_version = target_version
    @generate_libraries = generate_libraries
  end

  def find_client_root(ws:) = Scope.find_root(ws)

  def generate_scope(ws:, is_module:, name:, clients:)
    raise Error, "no template #{template.inspect}: choose #{TEMPLATES.join(" or ")}" unless TEMPLATES.include?(template)

    Scope.new(ws:, is_module:, name:, clients:, sdk: source, image:, target_version: @target_version, template:,
              ruby_version:, generate_libraries:).generated
  end

  def steep(ws:, path: nil) = Steep.new(ws:, image:, target_version: @target_version).check(path)

  # RubyGems turns a "-" into ".pre.": 1.0.0-beta.1 is published as 1.0.0.beta.1.
  def libraries_dist(version:, schema:)
    gem_version = version.tr("-", ".")
    core = Scope.codegen_with(source, image, "v#{version}", { "/schemas/schema.json" => schema },
                              ["release-core", "/schemas/schema.json", "/out", gem_version])
    gemspec = source.file(path: "sdk/dagger-sdk.gemspec").contents
                    .sub(%(spec.version = "0.0.0"), %(spec.version = #{gem_version.dump}))
    Dagger::Clients::Core.core.container.from(address: image)
                         .with_directory(path: "/sdk", source: source.directory(path: "sdk"))
                         .with_new_file(path: "/sdk/dagger-sdk.gemspec", contents: gemspec)
                         .with_directory(path: "/core", source: core)
                         .with_directory(path: "/dist", source: Dagger::Clients::Core.core.directory)
                         .with_workdir(path: "/sdk")
                         .with_exec(args: ["gem", "build", "dagger-sdk.gemspec", "--output",
                                           "/dist/dagger-sdk-#{gem_version}.gem"])
                         .with_workdir(path: "/core")
                         .with_exec(args: ["gem", "build", "dagger-clients-core.gemspec", "--output",
                                           "/dist/dagger-clients-core-#{gem_version}.gem"])
                         .directory(path: "/dist")
  end

  private

  def source = Dagger::Mod.module_source

  def image
    source.file(path: "images/ruby/Dockerfile").contents[/^FROM (\S+)/, 1] or
      raise Error, "images/ruby/Dockerfile of the SDK module has no FROM line"
  end
end
