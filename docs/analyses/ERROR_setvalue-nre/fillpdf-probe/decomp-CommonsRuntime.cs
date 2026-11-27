using System.Collections;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.RegularExpressions;
using iText.Commons.Utils;
using iText.Commons.Utils.Collections;

namespace iText.Commons.Internal.Runtime;

public static class CommonsRuntime
{
	public static int JRead(this Stream stream, byte[] buffer)
	{
		int num = stream.Read(buffer, 0, buffer.Length);
		if (num != 0)
		{
			return num;
		}
		return -1;
	}

	public static int JRead(this Stream stream, byte[] buffer, int offset, int count)
	{
		int num = stream.Read(buffer, offset, count);
		if (num != 0)
		{
			return num;
		}
		return -1;
	}

	public static V ComputeIfAbsent<K, V>(this IDictionary<K, V> dict, K key, Func<K, V> calculator)
	{
		if (!dict.ContainsKey(key))
		{
			return dict[key] = calculator(key);
		}
		return dict[key];
	}

	public static V GetOrDefault<K, V>(this IDictionary<K, V> dict, K key, V defaultValue)
	{
		if (!dict.ContainsKey(key))
		{
			return defaultValue;
		}
		return dict[key];
	}

	public static float NextFloat(this Random random)
	{
		double num = random.NextDouble();
		double num2 = Math.Pow(2.0, random.Next(-126, 128));
		if (!(num < 0.0))
		{
			_ = 0.0;
		}
		_ = (float)(num * num2);
		_ = 0f;
		return (float)(num * num2);
	}

	public static bool NextBoolean(this Random random)
	{
		return random.NextDouble() > 0.5;
	}

	public static bool After(this DateTime date, DateTime when)
	{
		return date.CompareTo(when) > 0;
	}

	public static bool Before(this DateTime date, DateTime when)
	{
		return date.CompareTo(when) < 0;
	}

	public static IEnumerable<T> Sorted<T>(this IEnumerable<T> source, Comparison<T> comp)
	{
		return source.OrderBy((T x) => x, Comparer<T>.Create(comp));
	}

	public static int LastIndexOf<T>(this IList<T> list, T item)
	{
		if (list is List<T>)
		{
			return ((List<T>)list).LastIndexOf(item);
		}
		for (int num = list.Count - 1; num >= 0; num--)
		{
			if (object.Equals(list[num], item))
			{
				return num;
			}
		}
		return -1;
	}

	public static KeyValuePair<K, V>? HigherEntry<K, V>(this SortedDictionary<K, V> dict, K key)
	{
		List<K> list = dict.Keys.ToList();
		int num = list.BinarySearch(key, dict.Comparer);
		num = ((num >= 0) ? (num + 1) : (~num));
		if (num == list.Count)
		{
			return null;
		}
		return new KeyValuePair<K, V>(list[num], dict[list[num]]);
	}

	public static T JRemoveFirst<T>(this LinkedList<T> list)
	{
		T value = list.First.Value;
		list.RemoveFirst();
		return value;
	}

	public static void JGetChars(this string str, int srcBegin, int srcEnd, char[] dst, int dstBegin)
	{
		str.CopyTo(srcBegin, dst, dstBegin, srcEnd - srcBegin);
	}

	public static string JSubstring(this string str, int beginIndex, int endIndex)
	{
		return str.Substring(beginIndex, endIndex - beginIndex);
	}

	public static TValue JRemove<TKey, TValue>(this IDictionary<TKey, TValue> dictionary, TKey key)
	{
		dictionary.TryGetValue(key, out var value);
		dictionary.Remove(key);
		return value;
	}

	public static TValue Get<TKey, TValue>(this IDictionary<TKey, TValue> col, TKey key)
	{
		TValue value = default(TValue);
		if (key != null)
		{
			col.TryGetValue(key, out value);
		}
		return value;
	}

	public static TValue Put<TKey, TValue>(this IDictionary<TKey, TValue> col, TKey key, TValue value)
	{
		TValue result = col.Get(key);
		col[key] = value;
		return result;
	}

	public static void AddAll<TKey, TValue>(this IDictionary<TKey, TValue> c, IDictionary<TKey, TValue> collectionToAdd)
	{
		foreach (KeyValuePair<TKey, TValue> item in collectionToAdd)
		{
			c[item.Key] = item.Value;
		}
	}

	public static void AddAll<T>(this IList<T> list, int index, IList<T> c)
	{
		for (int num = c.Count - 1; num >= 0; num--)
		{
			list.Insert(index, c[num]);
		}
	}

	public static bool IsEmpty<T>(this ICollection<T> c)
	{
		return c.Count == 0;
	}

	public static void AddAll<T>(this IList<T> list, IEnumerable<T> c)
	{
		foreach (T item in c)
		{
			list.Add(item);
		}
	}

	public static void AddAll<T>(this Stack<T> c, IEnumerable<T> collectionToAdd)
	{
		foreach (T item in collectionToAdd)
		{
			c.Push(item);
		}
	}

	public static bool Add<T>(this LinkedList<T> list, T elem)
	{
		list.AddLast(elem);
		return true;
	}

	public static bool Contains<TKey, TValue>(this IDictionary<TKey, TValue> dictionary, TKey key)
	{
		return dictionary.ContainsKey(key);
	}

	public static TValue Get<TKey, TValue>(this ConditionalWeakTable<TKey, TValue> table, TKey key) where TKey : class where TValue : class
	{
		TValue value = null;
		if (key != null)
		{
			table.TryGetValue(key, out value);
		}
		return value;
	}

	public static TValue Put<TKey, TValue>(this ConditionalWeakTable<TKey, TValue> table, TKey key, TValue value) where TKey : class where TValue : class
	{
		TValue val = table.Get(key);
		if (val != null)
		{
			table.Remove(key);
		}
		table.Add(key, value);
		return val;
	}

	public static void AddAll<T>(this ICollection<T> c, IEnumerable<T> collectionToAdd)
	{
		foreach (T item in collectionToAdd)
		{
			c.Add(item);
		}
	}

	public static T JRemoveAt<T>(this IList<T> list, int index)
	{
		T result = list[index];
		list.RemoveAt(index);
		return result;
	}

	public static void Add<T>(this IList<T> list, int index, T elem)
	{
		list.Insert(index, elem);
	}

	public static bool ContainsKey<TKey, TValue>(this ConditionalWeakTable<TKey, TValue> table, TKey key) where TKey : class where TValue : class
	{
		return table.Get(key) != null;
	}

	public static void Write(this Stream stream, int value)
	{
		stream.WriteByte((byte)value);
	}

	public static void Put(this IDictionary col, object key, object value)
	{
		if (key != null)
		{
			col[key] = value;
		}
	}

	public static int JRead(this BinaryReader stream, byte[] buffer, int offset, int count)
	{
		int num = stream.Read(buffer, offset, count);
		if (num != 0)
		{
			return num;
		}
		return -1;
	}

	public static ICollection<T> SubList<T>(this ICollection<T> collection, int fromIndex, int toIndex)
	{
		return collection.ToList().GetRange(fromIndex, toIndex - fromIndex);
	}

	public static List<T> SubList<T>(this IList<T> list, int fromIndex, int toIndex)
	{
		if (list is SingletonList<T>)
		{
			if (fromIndex == 0 && toIndex >= 1)
			{
				return new List<T>(list);
			}
			return new List<T>();
		}
		if (list is ReadOnlyCollection<T>)
		{
			return new List<T>(list).GetRange(fromIndex, toIndex - fromIndex);
		}
		return ((List<T>)list).GetRange(fromIndex, toIndex - fromIndex);
	}

	public static bool Matches(this string str, string regex)
	{
		return Regex.IsMatch(str, "^" + regex + "$");
	}

	public static long Seek(this FileStream fs, long offset)
	{
		return fs.Seek(offset, SeekOrigin.Begin);
	}

	public static void GetChars(this StringBuilder sb, int srcBegin, int srcEnd, char[] dst, int dstBegin)
	{
		sb.CopyTo(srcBegin, dst, dstBegin, srcEnd - srcBegin);
	}

	public static T[] ToArray<T>(this ICollection<T> col, T[] toArray)
	{
		int count = col.Count;
		T[] array;
		if (count <= toArray.Length)
		{
			col.CopyTo(toArray, 0);
			if (count != toArray.Length)
			{
				toArray[count] = default(T);
			}
			array = toArray;
		}
		else
		{
			array = new T[count];
			col.CopyTo(array, 0);
		}
		return array;
	}

	public static string JSubstring(this StringBuilder sb, int beginIndex, int endIndex)
	{
		return sb.ToString(beginIndex, endIndex - beginIndex);
	}

	public static void JReset(this MemoryStream stream)
	{
		stream.SetLength(0L);
	}

	public static Stack<T> Clone<T>(this Stack<T> stack)
	{
		return new Stack<T>(new Stack<T>(stack));
	}

	public static bool ContainsAll<T>(this ICollection<T> thisC, ICollection<T> otherC)
	{
		foreach (T item in otherC)
		{
			if (!thisC.Contains(item))
			{
				return false;
			}
		}
		return true;
	}

	public static string ReplaceFirst(this string input, string pattern, string replacement)
	{
		return new Regex(pattern).Replace(input, replacement, 1);
	}

	public static bool IsEmpty<T1, T2>(this ICollection<KeyValuePair<T1, T2>> collection)
	{
		return collection.Count == 0;
	}

	public static bool IsEmpty<T>(this Stack<T> collection)
	{
		return collection.Count == 0;
	}

	public static bool RemoveAll<T>(this IList<T> list, ICollection<T> c)
	{
		return BatchRemove(list, c, complement: false);
	}

	public static bool RetainAll<T>(this IList<T> list, ICollection<T> c)
	{
		return BatchRemove(list, c, complement: true);
	}

	private static bool BatchRemove<T>(IList<T> list, ICollection<T> c, bool complement)
	{
		bool result = false;
		int num = 0;
		for (int i = 0; i < list.Count; i++)
		{
			if (c.Contains(list[i]) == complement)
			{
				list[num++] = list[i];
			}
		}
		if (num != list.Count)
		{
			result = true;
			for (int num2 = list.Count - 1; num2 >= num; num2--)
			{
				list.RemoveAt(num2);
			}
		}
		return result;
	}

	public static bool RemoveAll<T>(this ICollection<T> toClean, ICollection<T> c)
	{
		bool flag = false;
		foreach (T item in c)
		{
			bool flag2;
			do
			{
				flag2 = toClean.Remove(item);
				flag = flag || flag2;
			}
			while (flag2);
		}
		return flag;
	}

	public static bool RetainAll<T>(this ICollection<T> toClean, ICollection<T> c)
	{
		IList<T> list = new List<T>();
		foreach (T item in toClean)
		{
			if (!c.Contains(item))
			{
				list.Add(item);
			}
		}
		return toClean.RemoveAll(list);
	}

	public static T PollFirst<T>(this SortedSet<T> set)
	{
		T val = set.First();
		set.Remove(val);
		return val;
	}

	public static void SetCharAt(this StringBuilder builder, int index, char ch)
	{
		builder[index] = ch;
	}

	public static T[] ToArray<T>(this ICollection<T> col)
	{
		T[] toArray = new T[col.Count];
		return col.ToArray(toArray);
	}

	public static bool EqualsIgnoreCase(this string str, string anotherString)
	{
		return string.Equals(str, anotherString, StringComparison.OrdinalIgnoreCase);
	}

	public static long Skip(this Stream s, long n)
	{
		s.Seek(n, SeekOrigin.Current);
		return n;
	}

	public static byte[] GetBytes(this string str, Encoding encoding)
	{
		return encoding.GetBytes(str);
	}

	public static void Write(this Stream stream, byte[] buffer)
	{
		stream.Write(buffer, 0, buffer.Length);
	}

	public static byte[] GetBytes(this string str, string encoding)
	{
		return EncodingUtil.GetEncoding(encoding).GetBytes(str);
	}

	public static byte[] GetBytes(this string str)
	{
		return Encoding.UTF8.GetBytes(str);
	}

	public static Assembly GetAssembly(this Type type)
	{
		return type.GetTypeInfo().Assembly;
	}

	public static string Name(this Encoding e)
	{
		return e.WebName.ToUpperInvariant();
	}

	public static string DisplayName(this Encoding e)
	{
		return e.WebName.ToUpperInvariant();
	}

	public static bool RegionMatches(this string s, bool ignoreCase, int toffset, string other, int ooffset, int len)
	{
		return string.Compare(s, toffset, other, ooffset, len, ignoreCase ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal) == 0;
	}

	public static bool StartsWith(this string s, string prefix, int pos)
	{
		int num = pos;
		int num2 = 0;
		int num3 = prefix.Length;
		if (pos < 0 || pos > s.Length - num3)
		{
			return false;
		}
		while (--num3 >= 0)
		{
			if (s[num++] != prefix[num2++])
			{
				return false;
			}
		}
		return true;
	}

	public static void ReadFully(this FileStream stream, byte[] bytes)
	{
		stream.Read(bytes, 0, bytes.Length);
	}

	public static T JRemove<T>(this LinkedList<T> list)
	{
		T value = list.First.Value;
		list.RemoveFirst();
		return value;
	}

	public static void ForEach<T>(this IList<T> collection, Action<T> action)
	{
		foreach (T item in collection)
		{
			action(item);
		}
	}

	public static void EnsureCapacity<T>(this List<T> list, int capacity)
	{
		if (capacity > list.Count)
		{
			list.Capacity = capacity;
		}
	}

	public static void RemoveIf<T>(this ICollection<T> collection, Func<T, bool> predicate)
	{
		for (int i = 0; i < collection.Count; i++)
		{
			T val = collection.ElementAt(i);
			if (predicate(val))
			{
				collection.Remove(val);
				i--;
			}
		}
	}

	public static bool RemoveIf<T>(this IList<T> list, Func<T, bool> predicate)
	{
		bool result = false;
		for (int i = 0; i < list.Count; i++)
		{
			T arg = list.ElementAt(i);
			if (predicate(arg))
			{
				list.RemoveAt(i);
				result = true;
				i--;
			}
		}
		return result;
	}

	public static T JGetFirst<T>(this LinkedList<T> list)
	{
		return list.First.Value;
	}

	public static T JGetLast<T>(this LinkedList<T> list)
	{
		return list.Last.Value;
	}

	public static StringBuilder JAppend(this StringBuilder sb, string str, int begin, int end)
	{
		return sb.Append(str, begin, end - begin);
	}

	public static string ToExternalForm(this Uri u)
	{
		return u.AbsoluteUri;
	}

	public static bool CanEncode(this Encoding encoding, char c)
	{
		return encoding.CanEncode(c.ToString());
	}

	public static bool CanEncode(this Encoding encoding, string chars)
	{
		byte[] bytes = Encoding.Unicode.GetBytes(chars);
		return encoding.CanEncode(bytes);
	}

	public static bool CanEncode(this Encoding encoding, byte[] src)
	{
		try
		{
			Encoding.Convert(Encoding.Unicode, EncodingUtil.GetEncoding(encoding.CodePage, new EncoderExceptionFallback(), new DecoderExceptionFallback()), src);
		}
		catch (EncoderFallbackException)
		{
			return false;
		}
		return true;
	}

	public static Uri ToUri(this string s)
	{
		return new Uri(s);
	}

	public static FileInfo ToFile(this string s)
	{
		return new FileInfo(s);
	}

	public static Uri ToUrl(this Uri u)
	{
		return u;
	}

	public static int CodePointAt(this string str, int index)
	{
		return char.ConvertToUtf32(str, index);
	}

	public static StringBuilder AppendCodePoint(this StringBuilder sb, int codePoint)
	{
		return sb.Append(char.ConvertFromUtf32(codePoint));
	}

	public static StringBuilder Delete(this StringBuilder sb, int beginIndex, int endIndex)
	{
		return sb.Remove(beginIndex, endIndex - beginIndex);
	}
}
You are not using the latest version of the tool, please update.
Latest version is '11.2.0.10050' (yours is '9.1.0.7988')
