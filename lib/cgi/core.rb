# frozen_string_literal: true
#--
# Methods for generating HTML, parsing CGI-related parameters, and
# generating HTTP responses.
#++
class CGI
  unless const_defined?(:Escape)
    module Escape
      @@accept_charset = "UTF-8" # :nodoc:
    end
    include Escape
    extend Escape
  end

  $CGI_ENV = ENV    # for FCGI support

  # String for carriage return
  CR  = "\015"

  # String for linefeed
  LF  = "\012"

  # Standard internet newline sequence
  EOL = CR + LF

  REVISION = '$Id$' #:nodoc:

  # Whether processing will be required in binary vs text
  NEEDS_BINMODE = File::BINARY != 0

  # Path separators in different environments.
  PATH_SEPARATOR = {'UNIX'=>'/', 'WINDOWS'=>'\\', 'MACINTOSH'=>':'}

  # HTTP status codes.
  HTTP_STATUS = {
    "OK"                  => "200 OK",
    "PARTIAL_CONTENT"     => "206 Partial Content",
    "MULTIPLE_CHOICES"    => "300 Multiple Choices",
    "MOVED"               => "301 Moved Permanently",
    "REDIRECT"            => "302 Found",
    "NOT_MODIFIED"        => "304 Not Modified",
    "BAD_REQUEST"         => "400 Bad Request",
    "AUTH_REQUIRED"       => "401 Authorization Required",
    "FORBIDDEN"           => "403 Forbidden",
    "NOT_FOUND"           => "404 Not Found",
    "METHOD_NOT_ALLOWED"  => "405 Method Not Allowed",
    "NOT_ACCEPTABLE"      => "406 Not Acceptable",
    "LENGTH_REQUIRED"     => "411 Length Required",
    "PRECONDITION_FAILED" => "412 Precondition Failed",
    "SERVER_ERROR"        => "500 Internal Server Error",
    "NOT_IMPLEMENTED"     => "501 Method Not Implemented",
    "BAD_GATEWAY"         => "502 Bad Gateway",
    "VARIANT_ALSO_VARIES" => "506 Variant Also Negotiates"
  }

  # :startdoc:

  # Synonym for ENV.
  def env_table
    ENV
  end

  # Synonym for $stdin.
  def stdinput
    $stdin
  end

  # Synonym for $stdout.
  def stdoutput
    $stdout
  end

  private :env_table, :stdinput, :stdoutput

  # :call-seq:
  #    http_header(content_type = 'text/html') -> string
  #    http_header(headers) -> string
  #
  # Creates and returns an HTTP header section as a multi-line string.
  #
  # The string always includes:
  #
  # - Header +Content-Type+ (with a default value if none given).
  # - A trailing newline, which delimits the header block;
  #   that last line is omitted from the examples below.
  #
  # <b>In Brief</b>
  #
  #   headers = {
  #     'charset' => 'iso-2022-jp',
  #     'connection' => 'keep-alive',
  #     'cookie' => 'foo=0',
  #     'expires' => Time.now + (60 * 60 * 24 * 365),
  #     'language' => 'en-US, en-CA',
  #     'length' =>  4096,
  #     'nph' => true,
  #     'server' => 'Apache/2.4.1 (Unix)',
  #     'status' => 'OK',
  #     'type' => 'text/xml',
  #     MyHeader: true
  #   }
  #
  #   puts cgi.http_header(headers)
  #   HTTP/1.0 200 OK
  #   Date: Mon, 01 Dec 2025 22:08:22 GMT
  #   Server: Apache/2.4.1 (Unix)
  #   Connection: keep-alive
  #   Content-Type: text/xml; charset=iso-2022-jp
  #   Content-Length: 4096
  #   Content-Language: en-US, en-CA
  #   Expires: Tue, 01 Dec 2026 22:05:30 GMT
  #   Set-Cookie: foo=0
  #   MyHeader: true
  #
  #   headers.delete('nph')
  #
  #   puts cgi.http_header(headers)
  #   Status: 200 OK
  #   Server: Apache/2.4.1 (Unix)
  #   Connection: keep-alive
  #   Content-Type: text/xml; charset=iso-2022-jp
  #   Content-Length: 4096
  #   Content-Language: en-US, en-CA
  #   Expires: Tue, 01 Dec 2026 22:05:30 GMT
  #   Set-Cookie: foo=0
  #   MyHeader: true
  #
  # <b>Arguments</b>
  #
  # With no argument given,
  # includes only header +Content-Type+ with its default value <tt>'text/html'</tt>:
  #
  #   puts cgi.http_header
  #   Content-Type: text/html
  #
  # With string argument +content_type+ given,
  # includes header +Content-Type+ with the given value:
  #
  #   puts cgi.http_header('text/xml')
  #   Content-Type: text/xml
  #
  # With hash argument +headers+ given,
  # includes a header for hash entry, whose name is based on the entry's key,
  # and whose value is the entry's value.
  #
  # <i>Recognized Keys</i>
  #
  # The following keys are recognized;
  # each is a lowercase string:
  #
  # <tt>'charset'</tt>::
  #   The character set of the body; appended to the +Content-Type+ header:
  #
  #     puts cgi.http_header('charset' => 'iso-2022-jp')
  #     Content-Type: text/html; charset=iso-2022-jp
  #
  # <tt>'connection'</tt>::
  #   Sets header +Connection+ to the given string:
  #
  #     puts cgi.http_header('connection' => 'keep-alive')
  #     Connection: keep-alive
  #     Content-Type: text/html
  #
  # <tt>'cookie'</tt>::
  #   Sets one or more +Set-Cookie+ headers to the given value, which may be:
  #
  #   - String cookie.
  #   - CGI::Cookie object.
  #   - Array of string cookies and CGI::Cookie objects.
  #   - A hash whose values are string cookies and CGI::Cookie objects
  #     (the keys are not used).
  #
  #   Examples:
  #
  #     foo_string = 'foo=0'
  #     bar_string = 'bar=1'
  #     foo_cookie = CGI::Cookie.new('foo', '0')
  #     bar_cookie = CGI::Cookie.new('bar', '1')
  #
  #     puts cgi.http_header('cookie' => foo_string)
  #     Content-Type: text/html
  #     Set-Cookie: foo=0
  #
  #     puts cgi.http_header('cookie' => foo_cookie)
  #     Content-Type: text/html
  #     Set-Cookie: foo=0; path=
  #
  #     puts cgi.http_header('cookie' => [foo_cookie, bar_string])
  #     Content-Type: text/html
  #     Set-Cookie: foo=0; path=
  #     Set-Cookie: bar=1
  #
  #     puts cgi.http_header('cookie' => {foo: foo_cookie, bar: bar_string})
  #     Content-Type: text/html
  #     Set-Cookie: foo=0; path=
  #     Set-Cookie: bar=1
  #
  #   These cookies are in addition to the cookies held
  #   in the <tt>@output_cookies</tt> variable.
  #
  # <tt>'expires'</tt>::
  #   Sets header +Expires+ to the given time,
  #   which must be a {Time}[https://docs.ruby-lang.org/en/master/Time.html] object:
  #
  #     puts cgi.http_header('expires' => Time.now + (60 * 60 * 24 * 365))
  #     Content-Type: text/html
  #     Expires: Tue, 01 Dec 2026 23:42:37 GMT
  #
  # <tt>'language'</tt>::
  #   Sets header +Content-Language+ to the given string:
  #
  #     puts cgi.http_header('language' => 'en-US, en-CA')
  #     Content-Type: text/html
  #     Content-Language: en-US, en-CA
  #
  # <tt>'length'</tt>::
  #   Sets header +Content-Length+ to the given value,
  #   which may be an integer or a string:
  #
  #     puts cgi.http_header('length' =>  4096)
  #     Content-Type: text/html
  #     Content-Length: 4096
  #
  #     puts cgi.http_header('length' =>  '4096')
  #     Content-Type: text/html
  #     Content-Length: 4096
  #
  # <tt>'nph'</tt>::
  #   If +true+:
  #
  #   - Adds protocol string and status code as first line.
  #   - Adds date as second line.
  #   - Adds headers +Server+ with no value,
  #     and +Connection+ with default value <tt>'close'</tt>;
  #     either or both values may be overridden with explicit values.
  #
  #   Examples:
  #
  #     puts cgi.http_header('nph' => true)
  #     HTTP/1.0 200 OK
  #     Date: Mon, 01 Dec 2025 19:42:22 GMT
  #     Server:
  #     Connection: close
  #     Content-Type: text/html
  #
  #     puts cgi.http_header('nph' => true, 'server' => 'Apache/2.4.1 (Unix)', 'connection' => 'keep-alive')
  #     HTTP/1.0 200 OK
  #     Date: Mon, 01 Dec 2025 20:00:41 GMT
  #     Server: Apache/2.4.1 (Unix)
  #     Connection: keep-alive
  #     Content-Type: text/html
  #
  # <tt>'server'</tt>::
  #   Sets header +Server+ to the given string:
  #
  #     puts cgi.http_header('server' => 'Apache/2.4.1 (Unix)')
  #     Server: Apache/2.4.1 (Unix)
  #     Content-Type: text/html
  #
  # <tt>'status'</tt>::
  #   Sets header +Status+ to the given string:
  #
  #     puts cgi.http_header('status' => '666 MyVeryOwnStatus')
  #     Status: 666 MyVeryOwnStatus
  #     Content-Type: text/html
  #
  #   If the given string is a key in the hash constant +CGI::HTTP_STATUS+,
  #   the status becomes the value for that key:
  #
  #     CGI::HTTP_STATUS
  #     # =>
  #     {"OK" => "200 OK",
  #      "PARTIAL_CONTENT" => "206 Partial Content",
  #      "MULTIPLE_CHOICES" => "300 Multiple Choices",
  #      "MOVED" => "301 Moved Permanently",
  #      "REDIRECT" => "302 Found",
  #      "NOT_MODIFIED" => "304 Not Modified",
  #      "BAD_REQUEST" => "400 Bad Request",
  #      "AUTH_REQUIRED" => "401 Authorization Required",
  #      "FORBIDDEN" => "403 Forbidden",
  #      "NOT_FOUND" => "404 Not Found",
  #      "METHOD_NOT_ALLOWED" => "405 Method Not Allowed",
  #      "NOT_ACCEPTABLE" => "406 Not Acceptable",
  #      "LENGTH_REQUIRED" => "411 Length Required",
  #      "PRECONDITION_FAILED" => "412 Precondition Failed",
  #      "SERVER_ERROR" => "500 Internal Server Error",
  #      "NOT_IMPLEMENTED" => "501 Method Not Implemented",
  #      "BAD_GATEWAY" => "502 Bad Gateway",
  #      "VARIANT_ALSO_VARIES" => "506 Variant Also Negotiates"}
  #
  #     puts cgi.http_header('status' => 'OK')
  #     Status: 200 OK
  #     Content-Type: text/html
  #
  #     puts cgi.http_header('status' => 'NOT_FOUND')
  #     Status: 404 Not Found
  #     Content-Type: text/html
  #
  # <tt>'type'</tt>::
  #   Sets +Content-Type+, overriding the default value <tt>'text/html'</tt>:
  #
  #     puts cgi.http_header('type' => 'text/xml')
  #     Content-Type: text/xml
  #
  # <i>Unrecognized Keys</i>
  #
  # Headers may also be set for unrecognized keys;
  # an unrecognized key becomes a header name with the given value:
  #
  #   puts cgi.http_header('length' => 0)  # Recognized key (lowercase string).
  #   Content-Type: text/html
  #   Content-Length: 0
  #
  #   puts cgi.http_header('Length' => 0)  # Unrecognized key (string key not lowercase).
  #   Content-Type: text/html
  #   Length: 0
  #
  #   puts cgi.http_header(length: 0)      # Unrecognized key (symbol key not string)
  #   Content-Type: text/html
  #   length: 0
  #
  # This method does not perform charset conversion.
  #
  # It's best to use this method (CGI#http_header), not its aliased method +header+,
  # which is provided only for backward compatibility.
  #
  # Method CGI#http_header is preferred because when +tag_maker+ is <tt>'html5'</tt>,
  # calling method +header+ generates an HTML +header+ element:
  #
  #   cgi = CGI.new(tag_maker: 'html5')
  #   puts cgi.http_header  # Works as expected.
  #   Content-Type: text/html
  #   puts cgi.header       # Maybe a surprise.
  #   <HEADER></HEADER>
  #
  def http_header(options='text/html')
    if options.is_a?(String)
      content_type = options
      buf = _header_for_string(content_type)
    elsif options.is_a?(Hash)
      if options.size == 1 && options.has_key?('type')
        content_type = options['type']
        buf = _header_for_string(content_type)
      else
        buf = _header_for_hash(options.dup)
      end
    else
      raise ArgumentError.new("expected String or Hash but got #{options.class}")
    end
    if defined?(MOD_RUBY)
      _header_for_modruby(buf)
      return ''
    else
      buf << EOL    # empty line of separator
      return buf
    end
  end # http_header()

  # This method is an alias for #http_header, when HTML5 tag maker is inactive.
  #
  # NOTE: use #http_header to create HTTP header blocks, this alias is only
  # provided for backwards compatibility.
  #
  # Using #header with the HTML5 tag maker will create a <header> element.
  alias :header :http_header

  def _no_crlf_check(str)
    if str
      str = str.to_s
      raise "A HTTP status or header field must not include CR and LF" if str =~ /[\r\n]/
      str
    else
      nil
    end
  end
  private :_no_crlf_check

  def _header_for_string(content_type) #:nodoc:
    buf = ''.dup
    if nph?()
      buf << "#{_no_crlf_check($CGI_ENV['SERVER_PROTOCOL']) || 'HTTP/1.0'} 200 OK#{EOL}"
      buf << "Date: #{CGI.rfc1123_date(Time.now)}#{EOL}"
      buf << "Server: #{_no_crlf_check($CGI_ENV['SERVER_SOFTWARE'])}#{EOL}"
      buf << "Connection: close#{EOL}"
    end
    buf << "Content-Type: #{_no_crlf_check(content_type)}#{EOL}"
    if @output_cookies
      @output_cookies.each {|cookie| buf << "Set-Cookie: #{_no_crlf_check(cookie)}#{EOL}" }
    end
    return buf
  end # _header_for_string
  private :_header_for_string

  def _header_for_hash(options)  #:nodoc:
    buf = ''.dup
    ## add charset to option['type']
    options['type'] ||= 'text/html'
    charset = options.delete('charset')
    options['type'] += "; charset=#{charset}" if charset
    ## NPH
    options.delete('nph') if defined?(MOD_RUBY)
    if options.delete('nph') || nph?()
      protocol = _no_crlf_check($CGI_ENV['SERVER_PROTOCOL']) || 'HTTP/1.0'
      status = options.delete('status')
      status = HTTP_STATUS[status] || _no_crlf_check(status) || '200 OK'
      buf << "#{protocol} #{status}#{EOL}"
      buf << "Date: #{CGI.rfc1123_date(Time.now)}#{EOL}"
      options['server'] ||= $CGI_ENV['SERVER_SOFTWARE'] || ''
      options['connection'] ||= 'close'
    end
    ## common headers
    status = options.delete('status')
    buf << "Status: #{HTTP_STATUS[status] || _no_crlf_check(status)}#{EOL}" if status
    server = options.delete('server')
    buf << "Server: #{_no_crlf_check(server)}#{EOL}" if server
    connection = options.delete('connection')
    buf << "Connection: #{_no_crlf_check(connection)}#{EOL}" if connection
    type = options.delete('type')
    buf << "Content-Type: #{_no_crlf_check(type)}#{EOL}" #if type
    length = options.delete('length')
    buf << "Content-Length: #{_no_crlf_check(length)}#{EOL}" if length
    language = options.delete('language')
    buf << "Content-Language: #{_no_crlf_check(language)}#{EOL}" if language
    expires = options.delete('expires')
    buf << "Expires: #{CGI.rfc1123_date(expires)}#{EOL}" if expires
    ## cookie
    if cookie = options.delete('cookie')
      case cookie
      when String, Cookie
        buf << "Set-Cookie: #{_no_crlf_check(cookie)}#{EOL}"
      when Array
        arr = cookie
        arr.each {|c| buf << "Set-Cookie: #{_no_crlf_check(c)}#{EOL}" }
      when Hash
        hash = cookie
        hash.each_value {|c| buf << "Set-Cookie: #{_no_crlf_check(c)}#{EOL}" }
      end
    end
    if @output_cookies
      @output_cookies.each {|c| buf << "Set-Cookie: #{_no_crlf_check(c)}#{EOL}" }
    end
    ## other headers
    options.each do |key, value|
      buf << "#{_no_crlf_check(key)}: #{_no_crlf_check(value)}#{EOL}"
    end
    return buf
  end # _header_for_hash
  private :_header_for_hash

  def nph?  #:nodoc:
    return /IIS\/(\d+)/ =~ $CGI_ENV['SERVER_SOFTWARE'] && $1.to_i < 5
  end

  def _header_for_modruby(buf)  #:nodoc:
    request = Apache::request
    buf.scan(/([^:]+): (.+)#{EOL}/o) do |name, value|
      $stderr.printf("name:%s value:%s\n", name, value) if $DEBUG
      case name
      when 'Set-Cookie'
        request.headers_out.add(name, value)
      when /^status$/i
        request.status_line = value
        request.status = value.to_i
      when /^content-type$/i
        request.content_type = value
      when /^content-encoding$/i
        request.content_encoding = value
      when /^location$/i
        request.status = 302 if request.status == 200
        request.headers_out[name] = value
      else
        request.headers_out[name] = value
      end
    end
    request.send_http_header
    return ''
  end
  private :_header_for_modruby

  # Print an HTTP header and body to $DEFAULT_OUTPUT ($>)
  #
  # :call-seq:
  #   cgi.out(content_type_string='text/html')
  #   cgi.out(headers_hash)
  #
  # +content_type_string+::
  #   If a string is passed, it is assumed to be the content type.
  # +headers_hash+::
  #   This is a Hash of headers, similar to that used by #http_header.
  # +block+::
  #   A block is required and should evaluate to the body of the response.
  #
  # <tt>Content-Length</tt> is automatically calculated from the size of
  # the String returned by the content block.
  #
  # If <tt>ENV['REQUEST_METHOD'] == "HEAD"</tt>, then only the header
  # is output (the content block is still required, but it is ignored).
  #
  # If the charset is "iso-2022-jp" or "euc-jp" or "shift_jis" then the
  # content is converted to this charset, and the language is set to "ja".
  #
  # Example:
  #
  #   cgi = CGI.new
  #   cgi.out{ "string" }
  #     # Content-Type: text/html
  #     # Content-Length: 6
  #     #
  #     # string
  #
  #   cgi.out("text/plain") { "string" }
  #     # Content-Type: text/plain
  #     # Content-Length: 6
  #     #
  #     # string
  #
  #   cgi.out("nph"        => true,
  #           "status"     => "OK",  # == "200 OK"
  #           "server"     => ENV['SERVER_SOFTWARE'],
  #           "connection" => "close",
  #           "type"       => "text/html",
  #           "charset"    => "iso-2022-jp",
  #             # Content-Type: text/html; charset=iso-2022-jp
  #           "language"   => "ja",
  #           "expires"    => Time.now + (3600 * 24 * 30),
  #           "cookie"     => [cookie1, cookie2],
  #           "my_header1" => "my_value",
  #           "my_header2" => "my_value") { "string" }
  #      # HTTP/1.1 200 OK
  #      # Date: Sun, 15 May 2011 17:35:54 GMT
  #      # Server: Apache 2.2.0
  #      # Connection: close
  #      # Content-Type: text/html; charset=iso-2022-jp
  #      # Content-Length: 6
  #      # Content-Language: ja
  #      # Expires: Tue, 14 Jun 2011 17:35:54 GMT
  #      # Set-Cookie: foo
  #      # Set-Cookie: bar
  #      # my_header1: my_value
  #      # my_header2: my_value
  #      #
  #      # string
  def out(options = "text/html") # :yield:

    options = { "type" => options } if options.kind_of?(String)
    content = yield
    options["length"] = content.bytesize.to_s
    output = stdoutput
    output.binmode if defined? output.binmode
    output.print http_header(options)
    output.print content unless "HEAD" == env_table['REQUEST_METHOD']
  end


  # Print an argument or list of arguments to the default output stream
  #
  #   cgi = CGI.new
  #   cgi.print    # default:  cgi.print == $DEFAULT_OUTPUT.print
  def print(*options)
    stdoutput.print(*options)
  end

  # :call-seq:
  #    CGI.parse(query_string) -> hash
  #
  # Returns a new hash built from name/value pairs in the given +query_string+:
  #
  #   query = 'foo=0&bar=1&foo=2&bar=3'
  #   CGI.parse(query)
  #   # => {"foo" => ["0", "2"], "bar" => ["1", "3"]}
  #
  def self.parse(query)
    params = {}
    query.split(/[&;]/).each do |pairs|
      key, value = pairs.split('=',2).collect{|v| CGI.unescape(v) }

      next unless key

      params[key] ||= []
      params[key].push(value) if value
    end

    params.default=[].freeze
    params
  end

  # Maximum content length of post data
  ##MAX_CONTENT_LENGTH  = 2 * 1024 * 1024

  # Maximum number of request parameters when multipart
  MAX_MULTIPART_COUNT = 128

  # Mixin module that provides the following:
  #
  # 1. Access to the CGI environment variables as methods.  See
  #    documentation to the CGI class for a list of these variables.  The
  #    methods are exposed by removing the leading +HTTP_+ (if it exists) and
  #    downcasing the name.  For example, +auth_type+ will return the
  #    environment variable +AUTH_TYPE+, and +accept+ will return the value
  #    for +HTTP_ACCEPT+.
  #
  # 2. Access to cookies, including the cookies attribute.
  #
  # 3. Access to parameters, including the params attribute, and overloading
  #    #[] to perform parameter value lookup by key.
  #
  # 4. The initialize_query method, for initializing the above
  #    mechanisms, handling multipart forms, and allowing the
  #    class to be used in "offline" mode.
  #
  module QueryExtension

    %w[ CONTENT_LENGTH SERVER_PORT ].each do |env|
      define_method(env.delete_prefix('HTTP_').downcase) do
        (val = env_table[env]) && Integer(val)
      end
    end

    %w[ AUTH_TYPE CONTENT_TYPE GATEWAY_INTERFACE PATH_INFO
        PATH_TRANSLATED QUERY_STRING REMOTE_ADDR REMOTE_HOST
        REMOTE_IDENT REMOTE_USER REQUEST_METHOD SCRIPT_NAME
        SERVER_NAME SERVER_PROTOCOL SERVER_SOFTWARE

        HTTP_ACCEPT HTTP_ACCEPT_CHARSET HTTP_ACCEPT_ENCODING
        HTTP_ACCEPT_LANGUAGE HTTP_CACHE_CONTROL HTTP_FROM HTTP_HOST
        HTTP_NEGOTIATE HTTP_PRAGMA HTTP_REFERER HTTP_USER_AGENT ].each do |env|
      define_method(env.delete_prefix('HTTP_').downcase) do
        env_table[env]
      end
    end

    # Get the raw cookies as a string.
    def raw_cookie
      env_table["HTTP_COOKIE"]
    end

    # Get the raw RFC2965 cookies as a string.
    def raw_cookie2
      env_table["HTTP_COOKIE2"]
    end

    # Get the cookies as a hash of cookie-name=>Cookie pairs.
    attr_accessor :cookies

    # Get the parameters as a hash of name=>values pairs, where
    # values is an Array.
    attr_reader :params

    # Get the uploaded files as a hash of name=>values pairs
    attr_reader :files

    # Set all the parameters.
    def params=(hash)
      @params.clear
      @params.update(hash)
    end

    ##
    # Parses multipart form elements according to
    #   https://www.w3.org/TR/html401/interact/forms.html#h-17.13.4.2
    #
    # Returns a hash of multipart form parameters with bodies of type StringIO or
    # Tempfile depending on whether the multipart form element exceeds 10 KB
    #
    #   params[name => body]
    #
    def read_multipart(boundary, content_length)
      ## read first boundary
      stdin = stdinput
      first_line = "--#{boundary}#{EOL}"
      content_length -= first_line.bytesize
      status = stdin.read(first_line.bytesize)
      raise EOFError.new("no content body")  unless status
      raise EOFError.new("bad content body") unless first_line == status
      ## parse and set params
      params = {}
      @files = {}
      boundary_rexp = /--#{Regexp.quote(boundary)}(#{EOL}|--)/
      boundary_size = "#{EOL}--#{boundary}#{EOL}".bytesize
      buf = ''.dup
      bufsize = 10 * 1024
      max_count = MAX_MULTIPART_COUNT
      n = 0
      tempfiles = []
      while true
        (n += 1) < max_count or raise StandardError.new("too many parameters.")
        ## create body (StringIO or Tempfile)
        body = create_body(bufsize < content_length)
        tempfiles << body if defined?(Tempfile) && body.kind_of?(Tempfile)
        class << body
          if method_defined?(:path)
            alias local_path path
          else
            def local_path
              nil
            end
          end
          attr_reader :original_filename, :content_type
        end
        ## find head and boundary
        head = nil
        separator = EOL * 2
        until head && matched = boundary_rexp.match(buf)
          if !head && pos = buf.index(separator)
            len  = pos + EOL.bytesize
            head = buf[0, len]
            buf  = buf[(pos+separator.bytesize)..-1]
          else
            if head && buf.size > boundary_size
              len = buf.size - boundary_size
              body.print(buf[0, len])
              buf[0, len] = ''
            end
            c = stdin.read(bufsize < content_length ? bufsize : content_length)
            raise EOFError.new("bad content body") if c.nil? || c.empty?
            buf << c
            content_length -= c.bytesize
          end
        end
        ## read to end of boundary
        m = matched
        len = m.begin(0)
        s = buf[0, len]
        if s =~ /(\r?\n)\z/
          s = buf[0, len - $1.bytesize]
        end
        body.print(s)
        buf = buf[m.end(0)..-1]
        boundary_end = m[1]
        content_length = -1 if boundary_end == '--'
        ## reset file cursor position
        body.rewind
        ## original filename
        /Content-Disposition:.* filename=(?:"(.*?)"|([^;\r\n]*))/i.match(head)
        filename = $1 || $2 || ''.dup
        filename = CGI.unescape(filename) if unescape_filename?()
        body.instance_variable_set(:@original_filename, filename)
        ## content type
        /Content-Type: (.*)/i.match(head)
        (content_type = $1 || ''.dup).chomp!
        body.instance_variable_set(:@content_type, content_type)
        ## query parameter name
        /Content-Disposition:.* name=(?:"(.*?)"|([^;\r\n]*))/i.match(head)
        name = $1 || $2 || ''
        if body.original_filename.empty?
          value=body.read.dup.force_encoding(@accept_charset)
          body.close! if defined?(Tempfile) && body.kind_of?(Tempfile)
          (params[name] ||= []) << value
          unless value.valid_encoding?
            if @accept_charset_error_block
              @accept_charset_error_block.call(name,value)
            else
              raise InvalidEncoding,"Accept-Charset encoding error"
            end
          end
          class << params[name].last;self;end.class_eval do
            define_method(:read){self}
            define_method(:original_filename){""}
            define_method(:content_type){""}
          end
        else
          (params[name] ||= []) << body
          @files[name]=body
        end
        ## break loop
        break if content_length == -1
      end
      raise EOFError, "bad boundary end of body part" unless boundary_end =~ /--/
      params.default = []
      params
    rescue Exception
      if tempfiles
        tempfiles.each {|t|
          if t.path
            t.close!
          end
        }
      end
      raise
    end # read_multipart
    private :read_multipart
    def create_body(is_large)  #:nodoc:
      if is_large
        require 'tempfile'
        body = Tempfile.new('CGI', encoding: Encoding::ASCII_8BIT)
      else
        begin
          require 'stringio'
          body = StringIO.new("".b)
        rescue LoadError
          require 'tempfile'
          body = Tempfile.new('CGI', encoding: Encoding::ASCII_8BIT)
        end
      end
      body.binmode if defined? body.binmode
      return body
    end
    def unescape_filename?  #:nodoc:
      user_agent = $CGI_ENV['HTTP_USER_AGENT']
      return false unless user_agent
      return /Mac/i.match(user_agent) && /Mozilla/i.match(user_agent) && !/MSIE/i.match(user_agent)
    end

    # offline mode. read name=value pairs on standard input.
    def read_from_cmdline
      require "shellwords"

      string = unless ARGV.empty?
        ARGV.join(' ')
      else
        if stdinput.tty?
          $stderr.print(
            %|(offline mode: enter name=value pairs on standard input)\n|
          )
        end
        array = readlines rescue nil
        if not array.nil?
            array.join(' ').gsub(/\n/n, '')
        else
            ""
        end
      end.gsub(/\\=/n, '%3D').gsub(/\\&/n, '%26')

      words = Shellwords.shellwords(string)

      if words.find{|x| /=/n.match(x) }
        words.join('&')
      else
        words.join('+')
      end
    end
    private :read_from_cmdline

    # A wrapper class to use a StringIO object as the body and switch
    # to a TempFile when the passed threshold is passed.
    # Initialize the data from the query.
    #
    # Handles multipart forms (in particular, forms that involve file uploads).
    # Reads query parameters in the @params field, and cookies into @cookies.
    def initialize_query()
      content_length = env_table['CONTENT_LENGTH']
      content_length = nil if content_length == ''
      if ("POST" == env_table['REQUEST_METHOD']) and
        %r|\Amultipart/form-data.*boundary=\"?([^\";,]+)\"?| =~ env_table['CONTENT_TYPE']
        current_max_multipart_length = @max_multipart_length.respond_to?(:call) ? @max_multipart_length.call : @max_multipart_length
        raise StandardError.new("too large multipart data.") if env_table['CONTENT_LENGTH'].to_i > current_max_multipart_length
        raise StandardError.new("no content length for multipart data.") if content_length.nil?
        boundary = $1.dup
        @multipart = true
        @params = read_multipart(boundary, Integer(content_length))
        append_query_string(@params)
      else
        @multipart = false
        @params = CGI.parse(
                    case env_table['REQUEST_METHOD']
                    when "GET", "HEAD"
                      if defined?(MOD_RUBY)
                        Apache::request.args or ""
                      else
                        env_table['QUERY_STRING'] or ""
                      end
                    when "POST"
                      stdinput.binmode if defined? stdinput.binmode
                      body = if content_length.nil?
                        stdinput.read || ''
                      else
                        stdinput.read(Integer(content_length)) || ''
                      end
                      # The query string is independent of the method (cgi#57).
                      # Body values stay first, so cgi[key] is unchanged when
                      # the same name is in both places.
                      query = env_table['QUERY_STRING'] || ""
                      if query.empty?
                        body
                      elsif body.empty?
                        query
                      else
                        "#{body}&#{query}"
                      end
                    else
                      read_from_cmdline
                    end.dup.force_encoding(@accept_charset)
                  )
        unless Encoding.find(@accept_charset) == Encoding::ASCII_8BIT
          @params.each do |key,values|
            values.each do |value|
              unless value.valid_encoding?
                if @accept_charset_error_block
                  @accept_charset_error_block.call(key,value)
                else
                  raise InvalidEncoding,"Accept-Charset encoding error"
                end
              end
            end
          end
        end
      end

      @cookies = CGI::Cookie.parse((env_table['HTTP_COOKIE'] or env_table['COOKIE']))
    end
    private :initialize_query

    def append_query_string(params)
      query = env_table['QUERY_STRING'] || ""
      return params if query.empty?
      CGI.parse(query).each do |key, values|
        (params[key] ||= []).concat(values)
      end
      params
    end
    private :append_query_string

    # Returns whether the form contained multipart/form-data
    def multipart?
      @multipart
    end

    # Get the value for the parameter with a given key.
    #
    # If the parameter has multiple values, only the first will be
    # retrieved; use #params to get the array of values.
    def [](key)
      params = @params[key]
      return '' unless params
      value = params[0]
      if @multipart
        if value
          return value
        elsif defined? StringIO
          StringIO.new("".b)
        else
          Tempfile.new("CGI",encoding: Encoding::ASCII_8BIT)
        end
      else
        str = if value then value.dup else "" end
        str
      end
    end

    # Return all query parameter names as an array of String.
    def keys(*args)
      @params.keys(*args)
    end

    # Returns true if a given query string parameter exists.
    def has_key?(*args)
      @params.has_key?(*args)
    end
    alias key? has_key?
    alias include? has_key?

  end # QueryExtension

  # Exception raised when there is an invalid encoding detected
  class InvalidEncoding < Exception; end

  # @@accept_charset is default accept character set.
  # This default value default is "UTF-8"
  # If you want to change the default accept character set
  # when create a new CGI instance, set this:
  #
  #   CGI.accept_charset = "EUC-JP"
  #
  @@accept_charset="UTF-8" if false # needed for rdoc?

  # :call-seq:
  #   CGI.accept_charset -> encoding
  #
  # Returns the default accept character set to be used for new \CGI instances;
  # see CGI.accept_charset=.
  def self.accept_charset
    @@accept_charset
  end

  # :call-seq:
  #    CGI.accept_charset = encoding
  #
  # Sets the default accept character set to be used for new \CGI instances;
  # returns the argument.
  #
  # The argument may be an Encoding object or an Encoding name;
  # see {Encodings}[https://docs.ruby-lang.org/en/master/language/encodings_rdoc.html]:
  #
  #   # The initial value.
  #   CGI.accept_charset # => #<Encoding:UTF-8>
  #   CGI.new
  #   # =>
  #   #<CGI:0x0000018991db6ae8
  #    @accept_charset=#<Encoding:UTF-8>,
  #    @accept_charset_error_block=nil,
  #    @cookies={},
  #    @max_multipart_length=134217728,
  #    @multipart=false,
  #    @options={accept_charset: #<Encoding:UTF-8>, max_multipart_length: 134217728},
  #    @output_cookies=nil,
  #    @output_hidden=nil,
  #    @params={}>
  #
  #   # Set by Encoding name.
  #   CGI.accept_charset = 'US-ASCII' # => "US-ASCII"
  #   CGI.new
  #   # =>
  #   #<CGI:0x0000018991cf4100
  #    @accept_charset="US-ASCII",
  #    @accept_charset_error_block=nil,
  #    @cookies={},
  #    @max_multipart_length=134217728,
  #    @multipart=false,
  #    @options={accept_charset: "US-ASCII", max_multipart_length: 134217728},
  #    @output_cookies=nil,
  #    @output_hidden=nil,
  #    @params={}>
  #
  #   # Set by Encoding object.
  #   CGI.accept_charset = Encoding::ASCII_8BIT # => #<Encoding:BINARY (ASCII-8BIT)>
  #   CGI.new
  #   # =>
  #   #<CGI:0x0000018991cfc800
  #    @accept_charset=#<Encoding:BINARY (ASCII-8BIT)>,
  #    @accept_charset_error_block=nil,
  #    @cookies={},
  #    @max_multipart_length=134217728,
  #    @multipart=false,
  #    @options={accept_charset: #<Encoding:BINARY (ASCII-8BIT)>, max_multipart_length: 134217728},
  #    @output_cookies=nil,
  #    @output_hidden=nil,
  #    @params={}>
  #
  # The given encoding is not checked in this method,
  # but if it is invalid, a call to CGI.new will fail:
  #
  #   CGI.accept_charset = 'foo'
  #   CGI.new  # Raises ArgumentError: unknown encoding name - foo
  #
  def self.accept_charset=(accept_charset)
    @@accept_charset=accept_charset
  end

  # Return the accept character set for this CGI instance.
  attr_reader :accept_charset

  # @@max_multipart_length is the maximum length of multipart data.
  # The default value is 128 * 1024 * 1024 bytes
  #
  # The default can be set to something else in the CGI constructor,
  # via the :max_multipart_length key in the option hash.
  #
  # See CGI.new documentation.
  #
  @@max_multipart_length= 128 * 1024 * 1024

  # :call-seq:
  #   CGI.new(options = {}) -> new_cgi
  #   CGI.new(tag_maker) -> new_cgi
  #   CGI.new(options = {}) {|name, value| ... } -> new_cgi
  #   CGI.new(tag_maker) {|name, value| ... } -> new_cgi
  #
  # Returns a new \CGI object.
  #
  # The behavior of this method depends _strongly_ on whether it is called
  # within a standard \CGI call environment;
  # that is, whether <tt>ENV['REQUEST_METHOD']</tt> is defined.
  #
  # <b>Within a Standard Call Environment</b>
  #
  # This section assumes that <tt>ENV['REQUEST_METHOD']</tt> is defined;
  # for example:
  #
  #   ENV['REQUEST_METHOD'] # => "GET"
  #
  # With no argument and no block given, returns a new \CGI object with default values:
  #
  #   cgi = CGI.new
  #   cgi
  #   # =>
  #   #<CGI:0x00000189917aff00
  #    @accept_charset=#<Encoding:UTF-8>,
  #    @accept_charset_error_block=nil,
  #    @cookies={},
  #    @max_multipart_length=134217728,
  #    @multipart=false,
  #    @options={accept_charset: #<Encoding:UTF-8>, max_multipart_length: 134217728},
  #    @output_cookies=nil,
  #    @output_hidden=nil,
  #    @params={}>
  #
  # With hash argument +options+ given and no block given,
  # returns a new \CGI object with the given options.
  #
  # The options may be:
  #
  # - <tt>accept_charset: _encoding_</tt>:
  #   specifies the encoding of the received query string.
  #
  #   Value  _encoding_ may be
  #   an {Encoding object}[https://docs.ruby-lang.org/en/master/encodings_rdoc.html#label-Encoding+Objects]
  #   or an {encoding name}[https://docs.ruby-lang.org/en/master/encodings_rdoc.html#label-Names+and+Aliases]:
  #
  #     CGI.new(accept_charset: 'EUC-JP')
  #
  #   If the option is not given,
  #   the default value is the class default encoding.
  #
  #   <em>Note:</em> The <tt>accept_charset</tt> method returns the HTTP Accept-Charset
  #   header value, not the configured encoding. The configured encoding is used
  #   internally for query string parsing.
  #
  # - <tt>max_multipart_length: _size_</tt>:
  #   specifies maximum size (in bytes) of multipart data.
  #
  #   The _size_ may be:
  #
  #   - A positive integer.
  #
  #       CGI.new(max_multipart_length: 1024 * 1024)
  #
  #
  #   - A lambda to be evaluated when the request is parsed.
  #     This is useful when determining whether to accept multipart data
  #     (e.g. by consulting a registered user's upload allowance).
  #
  #       CGI.new(max_multipart_length: -> {check_filesystem})
  #
  #   If the option is not given, the default is +134217728+, specifying a maximum size of 128 megabytes.
  #
  #   <em>Note:</em> This option configures internal behavior only.
  #   There is no public method to retrieve this value after initialization.
  #
  # - <tt>tag_maker: _html_version_</tt>:
  #   specifies a version of HTML;
  #   this determines which tag-generating instance methods
  #   (such as +html+, +head+, +body+, etc.) are to be loaded.
  #
  #   Value _html_version_ may be one of:
  #
  #   - <tt>'html3'</tt>: {HTML version 3}[https://www.w3.org/MarkUp/html3/Contents.html].
  #   - <tt>'html4'</tt>: {HTML version 4}[https://www.w3.org/TR/html4].
  #   - <tt>'html4Tr'</tt>: {HTML 4.0 Transitional}[https://www.w3.org/TR/html4/sgml/loosedtd.html].
  #   - <tt>'html4Fr'</tt>: {HTML 4.0 with Framesets}[https://www.w3.org/TR/html4/present/frames.html].
  #   - <tt>'html5'</tt>: {HTML version 5}[https://html.spec.whatwg.org/multipage].
  #
  #   Example:
  #
  #     CGI.new(tag_maker: 'html5')
  #
  #   If the option is not given (or if an invalid value is given),
  #   no tag-generating methods are loaded.
  #
  #   Examples:
  #
  #     CGI.new.respond_to?(:html)                       # => false  # Tag-generating methods not loaded.
  #     CGI.new(tag_maker: 'html3').respond_to?(:html)   # => true   # Tag-generating methods loaded.
  #     # Tag 'button' is new in HTML 4.
  #     CGI.new(tag_maker: 'html3').respond_to?(:button) # => false
  #     CGI.new(tag_maker: 'html4').respond_to?(:button) # => true
  #     # Tag 'canvas' is new in HTML 5.
  #     CGI.new(tag_maker: 'html4').respond_to?(:canvas) # => false
  #     CGI.new(tag_maker: 'html5').respond_to?(:canvas) # => true
  #     # Value is case-sensitive.
  #     CGI.new(tag_maker: 'HTML4').respond_to?(:html)   # => false
  #
  #   You can determine exactly which methods have been loaded;
  #   this example captures the methods loaded by <tt>'html4'</tt>:
  #
  #     methods_loaded = CGI.new('html4').methods - CGI.new.methods
  #     methods_loaded.size # => 98
  #     methods_loaded.sort.take(10)
  #     # => [:a, :abbr, :acronym, :address, :area, :b, :base, :bdo, :big, :blockquote]
  #
  # With string argument +tag_maker+ given as _tag_maker_ and no block given,
  # equivalent to <tt>CGI.new(tag_maker: _tag_maker_)</tt>:
  #
  #   CGI.new('html5')
  #
  # <b>Outside a Standard Call Environment</b>
  #
  # This section assumes that <tt>ENV['REQUEST_METHOD']</tt> is not defined;
  # for example:
  #
  #   ENV['REQUEST_METHOD'] # => nil
  #
  # In this mode, the method reads its parameters
  # from the command line or (failing that) from standard input;
  # returns a new \CGI object.
  #
  # Parameters from command line:
  #
  #   $ cat t.rb
  #   require 'cgi'
  #   cgi = CGI.new
  #   p cgi.params
  #   ruby t.rb foo=0 bar=1 foo=2 bar=3
  #   {"foo" => ["0", "2"], "bar" => ["1", "3"]}
  #
  # Parameters from standard input:
  #
  #   cgi = CGI.new
  #   (offline mode: enter name=value pairs on standard input)
  #   foo=0
  #   bar=1
  #   ^D
  #   cgi.params
  #   # => {"foo" => ["0"], "bar" => ["1"]}
  #
  # The end-of-file character is Ctrl-D on a Unix-like system (as above),
  # or Ctrl-Z on Windows.
  #
  # Otherwise, cookies and other parameters are parsed automatically from the standard CGI locations,
  # which vary according to the request method.
  #
  # <b>Options vs Public Methods</b>
  #
  # Some initialization options configure internal behavior only and do not provide
  # corresponding public getter methods:
  #
  # - <tt>accept_charset</tt>: Configures internal encoding for parsing.
  #   The <tt>accept_charset</tt> method returns the HTTP Accept-Charset header.
  # - <tt>max_multipart_length</tt>: Configures internal multipart size limits.
  #   No public getter method is available.
  # - <tt>tag_maker</tt>: Loads HTML generation methods (publicly accessible).
  #
  # <b>Block</b>
  #
  # If a block is given, its code is stored as a Proc;
  # whenever CGI::InvalidEncoding would be raised, the proc is called instead.
  #
  # In this example, the proc simply saves the error:
  #
  #   encoding_errors = {}
  #   CGI.new(accept_charset: 'EUC-JP') do |name,value|
  #     encoding_errors[name] = value
  #   end
  #   # =>
  #   #<CGI:0x000002b0ec11bcd8
  #    @accept_charset="EUC-JP",
  #    @accept_charset_error_block=#<Proc:0x000002b0ed2ee190 (irb):146>,
  #    @cookies={},
  #    @max_multipart_length=134217728,
  #    @multipart=false,
  #    @options={accept_charset: "EUC-JP", max_multipart_length: 134217728},
  #    @output_cookies=nil,
  #    @output_hidden=nil,
  #    @params={}>
  #
  def initialize(options = {}, &block) # :yields: name, value
    @accept_charset_error_block = block_given? ? block : nil
    @options={
      :accept_charset=>@@accept_charset,
      :max_multipart_length=>@@max_multipart_length
    }
    case options
    when Hash
      @options.merge!(options)
    when String
      @options[:tag_maker]=options
    end
    @accept_charset=@options[:accept_charset]
    @max_multipart_length=@options[:max_multipart_length]
    if defined?(MOD_RUBY) && !ENV.key?("GATEWAY_INTERFACE")
      Apache.request.setup_cgi_env
    end

    extend QueryExtension
    @multipart = false

    initialize_query()  # set @params, @cookies
    @output_cookies = nil
    @output_hidden = nil

    case @options[:tag_maker]
    when "html3"
      require_relative 'html'
      extend Html3
      extend HtmlExtension
    when "html4"
      require_relative 'html'
      extend Html4
      extend HtmlExtension
    when "html4Tr"
      require_relative 'html'
      extend Html4Tr
      extend HtmlExtension
    when "html4Fr"
      require_relative 'html'
      extend Html4Tr
      extend Html4Fr
      extend HtmlExtension
    when "html5"
      require_relative 'html'
      extend Html5
      extend HtmlExtension
    end
  end

end   # class CGI
