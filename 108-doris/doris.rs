use std::io;
use std::sync::{
    Arc,
    atomic::{AtomicUsize, Ordering},
};
use socket2::SockRef;
use std::{env, process};
use tokio::{
    net::TcpStream,
    task::JoinSet,
    time::{Duration, sleep},
};
use tokio_native_tls::{TlsConnector, TlsStream};

static counter_dial: AtomicUsize = AtomicUsize::new(0);

#[tokio::main]
async fn main() {
    launch(Arc::new(Args::parse())).await;
}

#[derive(Debug)]
struct Args {
    host: String,
    port: String,
    path: String,
    tls: bool,
    rampup: u64,
    interval: u64,
    workers: usize,
    mode: String,
}

impl Args {
    fn parse() -> Self {
        let mut args = env::args().skip(1);
        let mut positional = Vec::new();

        let mut tls = false;
        let mut rampup = 1;
        let mut interval = 1;
        let mut workers = 10;
        let mut mode = String::from("post");

        while let Some(arg) = args.next() {
            match arg.as_str() {
                "--tls" => tls = true,
                "--rampup" => rampup = parse_int(args.next(), &arg),
                "--interval" => interval = parse_int(args.next(), &arg),
                "--workers" => workers = parse_int(args.next(), &arg),
                "--mode" => {
                    mode = args.next().unwrap_or_else(|| error("Missing mode"));

                    if !matches!(mode.as_str(), "get" | "post") {
                        error("Mode must be 'get' or 'post'");
                    }
                }
                "-h" | "--help" => {
                    println!("{USAGE}");
                    process::exit(0);
                }
                "--" => {
                    positional.extend(args);
                    break;
                }
                _ if arg.starts_with('-') => {
                    error(&format!("Unknown option: {arg}"));
                }
                _ => positional.push(arg),
            }
        }

        let [host, port, path]: [String; 3] = positional
            .try_into()
            .unwrap_or_else(|_| error("Expected host, port and path"));

        Self {
            host,
            port,
            path,
            tls,
            rampup,
            interval,
            workers,
            mode,
        }
    }
}

fn parse_int<T: std::str::FromStr>(value: Option<String>, name: &str) -> T {
    value
        .unwrap_or_else(|| error(&format!("Missing value for {name}")))
        .parse()
        .unwrap_or_else(|_| error(&format!("Invalid integer for {name}")))
}

fn error(message: &str) -> ! {
    eprintln!("error: {message}\n{USAGE}");
    process::exit(2);
}

const USAGE: &str = "\
Usage: doris <host> <port> <path> [options]

Options:
  --tls              Enable TLS
  --rampup <N>       [default: 1]
  --interval <N>     [default: 1]
  --workers <N>      [default: 10]
  --mode <get|post>  [default: post]
  -h, --help         Show help";

async fn launch(args: Arc<Args>) {
    let mut tasks = JoinSet::new();

    loop {
        while let Some(res) = tasks.try_join_next() {
            if let Err(err) = res {
                eprintln!("Worker error: {err}");
            }
        }

        while tasks.len() < args.workers {
            tasks.spawn(work(Arc::clone(&args)));
        }

        sleep(Duration::from_secs_f64(
            args.rampup as f64 / args.workers as f64,
        ))
        .await;
    }
}


enum Connection {
    Tcp(TcpStream),
    Tls(TlsStream<TcpStream>),
}

async fn work(args: Arc<Args>) {
    loop {
        sleep(Duration::from_secs(args.rampup)).await;

        if let Ok(Some(conn)) = dial(Arc::clone(&args)).await {
            let count = counter_dial.fetch_add(1, Ordering::Relaxed) + 1;
            println!("Connection: {count}");
            doris(conn, Arc::clone(&args)).await; 
        }
    }
}

async fn dial(args: Arc<Args>) -> io::Result<Option<Connection>> {
    let addr = format!("{}:{}", args.host, args.port);
    
    let stream = match TcpStream::connect(
    &addr    
      ).await {
          Ok(stream) => stream,
          Err(_) => {
              println!("No created");
              return Ok(None);
          }
      };

      let socket = SockRef::from(&stream);

      socket.set_recv_buffer_size(128)?;
      socket.set_send_buffer_size(128)?;
      socket.set_linger(Some(Duration::ZERO))?;

      if args.tls {
          let ctx = native_tls::TlsConnector::new()
              .map_err(io::Error::other)?;

          let connector = TlsConnector::from(ctx);

          match connector.connect(&args.host, stream).await {
              Ok(tls_stream) => {
                  Ok(Some(Connection::Tls(tls_stream)))
              }
              Err(_) => {
                  println!("No connection...");
                  Ok(None)
              }
          }
      } else {
          Ok(Some(Connection::Tcp(stream)))
      }
}

async fn doris(conn: Connection, args: Arc<Args>) {
}
