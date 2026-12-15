use std::io::{self, Write};

fn main() {
    let mut input = String::new();
    let mut products: Vec<Product> = Vec::new();

    loop {
        print!("> ");
        io::stdout().flush().unwrap();

        input.clear();

        if io::stdin().read_line(&mut input).unwrap() == 0 {
            break;
        }

        let mut parts = input.split_whitespace();

        match parts.next() {
            Some("quit") => break,
            Some("help") => println!("Commands: add, get, remove, list, help, quit"),
            Some("add") => add(&mut products, parts),
            Some("get") => get(&products, parts),
            Some("remove") => match remove(&mut products, parts) {
                Ok(()) => println!("OK"),
                Err(err) => println!("ERROR: {err}"),
            },
            Some("list") => list(&products),
            None => continue,
            _ => println!("Unknown command"),
        }
    }
}

struct Product {
    name: String,
    quantity: u32,
}

fn add(products: &mut Vec<Product>, mut parts: std::str::SplitWhitespace<'_>) {
    let name = parts.next();
    let quantity = parts.next().and_then(|s| s.parse::<u32>().ok());
    
    match (name, quantity, parts.next()) {
        (Some(name), Some(quantity), None) => {
            if let Some(product) = products.iter_mut().find(|p| p.name == name) {
                let Some(total) = product.quantity.checked_add(quantity) else {
                    println!("ERROR: quantity overflow");
                    return;
                };
                
                product.quantity += total;
            } else {
                products.push(Product {
                    name: name.to_owned(),
                    quantity,
                });
            }
            println!("OK");
        }
        _ => println!("UsageL add <name> <quantity>"),
    }
}

fn get(products: &[Product], mut parts: std::str::SplitWhitespace<'_>) {
    let (Some(name), None) = (parts.next(), parts.next()) else {
        println!("Usage: get <name>");
        return;
    };

    match products.iter().find(|p| p.name == name) {
        Some(product) => println!("{}", product.quantity),
        None => println!("Product not found"),
    }
}

fn remove(products: &mut [Product], mut parts: std::str::SplitWhitespace<'_>) -> Result<(), &'static str> {
    let name = parts.next().ok_or("Missing name")?;
    let quantity = parts.next().ok_or("Missing quantity")?.parse::<u32>().map_err(|_| "Invalid quantity")?;

    if parts.next().is_some() {
        return Err("Too many arguments");
    }

    let product = products.iter_mut().find(|p| p.name == name).ok_or("Product nor found")?;

    product.quantity = product.quantity.checked_sub(quantity).ok_or("Insufficient stock")?;

    Ok(())
}

fn list(products: &[Product]) {
    for product in products {
        println!("{} {}", product.name, product.quantity);
    }
}
