pub struct RustMaths;

impl RustMaths {
    /// Sums all primes in the range [2, num).
    /// Note: despite the name, this returns the sum of the primes, not their count.
    pub fn get_prime_count(num: i64) -> i64 {
        let mut total: i64 = 0;

        for n in 2..num {
            let mut is_prime = true;

            // Equivalent to GDScript's range(2, int(sqrt(n)) + 1)
            let limit = (n as f64).sqrt() as i64;
            for j in 2..=limit {
                if n % j == 0 {
                    is_prime = false;
                    break;
                }
            }

            if is_prime {
                total += n;
            }
        }

        total
    }
}

fn main() {
    println!("{}", RustMaths::get_prime_count(10)); // 2 + 3 + 5 + 7 = 17
}