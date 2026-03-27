// Pollard's Rho (Brent variant) factorization for Telegram's PQ challenge.
//
// This is a Dart port of Telethon's Factorization class.
import 'dart:math';

/// Provides fast factorization of large integers using Pollard's Rho algorithm
/// with Brent's improvement.
class Factorization {
  /// Factorizes the given large integer [pq] into two prime factors.
  ///
  /// Returns a tuple (p, q) where p < q and p * q == pq.
  ///
  /// Implementation based on:
  /// https://comeoncodeon.wordpress.com/2010/09/18/pollard-rho-brent-integer-factorization/
  static (BigInt, BigInt) factorize(BigInt pq) {
    if (pq % BigInt.two == BigInt.zero) {
      return (BigInt.two, pq ~/ BigInt.two);
    }

    final random = Random.secure();

    BigInt randomBigInt(BigInt max) {
      final bytes = (max.bitLength + 7) ~/ 8;
      while (true) {
        var result = BigInt.zero;
        for (var i = 0; i < bytes; i++) {
          result = (result << 8) | BigInt.from(random.nextInt(256));
        }
        result = result % max;
        if (result > BigInt.zero) return result;
      }
    }

    var y = randomBigInt(pq);
    var c = randomBigInt(pq);
    var m = randomBigInt(pq);
    var g = BigInt.one;
    var r = BigInt.one;
    var q = BigInt.one;
    BigInt x;
    BigInt ys;
    x = BigInt.zero;
    ys = BigInt.zero;

    while (g == BigInt.one) {
      x = y;
      for (var i = BigInt.zero; i < r; i += BigInt.one) {
        y = (y * y + c) % pq;
      }
      var k = BigInt.zero;
      while (k < r && g == BigInt.one) {
        ys = y;
        final limit = m < (r - k) ? m : (r - k);
        for (var i = BigInt.zero; i < limit; i += BigInt.one) {
          y = (y * y + c) % pq;
          q = q * (x - y).abs() % pq;
        }
        g = gcd(q, pq);
        k += m;
      }
      r *= BigInt.two;
    }

    if (g == pq) {
      while (true) {
        ys = (ys * ys + c) % pq;
        g = gcd((x - ys).abs(), pq);
        if (g > BigInt.one) break;
      }
    }

    final p = g;
    final q2 = pq ~/ g;
    return p < q2 ? (p, q2) : (q2, p);
  }

  /// Computes the Greatest Common Divisor of [a] and [b].
  static BigInt gcd(BigInt a, BigInt b) {
    while (b != BigInt.zero) {
      final temp = b;
      b = a % b;
      a = temp;
    }
    return a;
  }
}
